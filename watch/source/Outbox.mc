import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;
import Toybox.Timer;

// Store-then-send outbox. Every audio block is written to Application.Storage
// first, then sent in order, one request at a time, only while nothing is
// recording. A block is deleted only after the server answers 200, so nothing
// is lost when the phone is out of range or the app is closed mid-send.
//
// Storage layout:
//   "outbox"        Array<String>  note ids, oldest first
//   "m:<id>"        Dictionary     {"w" written, "s" sent, "c" closed, "f" failures, "d" done tries}
//   "b:<id>:<seq>"  ByteArray      one audio block (<= 16 KB)
//
// Counters are cached in memory and written every META_SAVE_EVERY changes:
// on a real watch, several flash writes a second made buttons lag. After a
// crash, closeInterrupted() scans forward for blocks written after the last
// save.
class Outbox {
    const META_SAVE_EVERY = 10;
    const BACKOFF_START_MS = 2000;
    const BACKOFF_MAX_MS = 60000;
    const MAX_DONE_TRIES = 5;
    // A reply lost between phone and watch would block the queue forever:
    // after this long, cancel and send again (the server keeps one copy per
    // seq). /done may take longer on the server.
    const CHUNK_TIMEOUT_MS = 10000;
    const DONE_TIMEOUT_MS = 30000;
    // Slow or missing replies are normal on the phone link and retry by
    // themselves, so they stay off the screen ("Sending 1 note..." is
    // enough) until sending has failed for this long.
    const QUIET_FAIL_MS = 60000;
    var failingSince = 0;   // System.getTimer() of the first failure since the last success; 0 = none
    // Never send while recording: on a real watch it made the phone link drop
    // replies and froze buttons; sending alone runs about twice as fast.

    var rec as Recorder;
    var sending = false;
    var waiting = false;
    var backoffMs = BACKOFF_START_MS;
    var timer as Timer.Timer;

    var curNote = "";
    var curSeq = -1;
    var curKind = "";   // "chunk" or "done"

    var ids as Array<String>? = null;
    var metas as Dictionary = {};
    var dirty as Dictionary = {};
    var changes = 0;

    function initialize(recorder as Recorder) {
        rec = recorder;
        timer = new Timer.Timer();
    }

    // ---- storage ------------------------------------------------------

    function noteIds() as Array<String> {
        if (ids == null) {
            var stored = Application.Storage.getValue("outbox");
            ids = stored == null ? ([] as Array<String>) : (stored as Array<String>);
        }
        return ids as Array<String>;
    }

    function saveIds() as Void {
        Application.Storage.setValue("outbox", noteIds());
    }

    function meta(id as String) as Dictionary {
        var m = metas[id];
        if (m == null) {
            m = Application.Storage.getValue("m:" + id);
            if (m == null) {
                m = {"w" => 0, "s" => 0, "c" => false, "f" => 0};
            }
            metas[id] = m;
        }
        return m as Dictionary;
    }

    function touchMeta(id as String, m as Dictionary) as Void {
        metas[id] = m;
        dirty[id] = true;
        changes += 1;
        if (changes >= META_SAVE_EVERY) {
            flush();
        }
    }

    function saveMeta(id as String, m as Dictionary) as Void {
        metas[id] = m;
        dirty.remove(id);
        Application.Storage.setValue("m:" + id, m);
    }

    function flush() as Void {
        var keys = dirty.keys();
        for (var i = 0; i < keys.size(); i++) {
            var id = keys[i] as String;
            if (metas[id] != null) {
                Application.Storage.setValue("m:" + id, metas[id]);
            }
        }
        dirty = {};
        changes = 0;
    }

    function blockKey(id as String, seq as Number) as String {
        return "b:" + id + ":" + seq;
    }

    function openNote(id as String) as Void {
        noteIds().add(id);
        saveIds();
        saveMeta(id, {"w" => 0, "s" => 0, "c" => false, "f" => 0});
    }

    // False when storage is full (the block is not kept).
    function append(id as String, bytes as ByteArray) as Boolean {
        var m = meta(id);
        var seq = m["w"] as Number;
        try {
            Application.Storage.setValue(blockKey(id, seq), bytes);
        } catch (e) {
            return false;
        }
        m["w"] = seq + 1;
        touchMeta(id, m);
        pump();
        return true;
    }

    function closeNote(id as String) as Void {
        var m = meta(id);
        m["c"] = true;
        saveMeta(id, m);
        pump();
    }

    // At app start nothing is recording, so any open note was cut off by the
    // app closing: close it so it sends instead of blocking the queue.
    function closeInterrupted() as Void {
        var list = noteIds();
        for (var i = 0; i < list.size(); i++) {
            var m = meta(list[i]);
            var w = m["w"] as Number;
            var found = w;
            while (Application.Storage.getValue(blockKey(list[i], found)) != null) {
                found += 1;
            }
            if (found != w || !(m["c"] as Boolean)) {
                m["w"] = found;
                m["c"] = true;
                saveMeta(list[i], m);
            }
        }
    }

    // [notes waiting, blocks waiting]
    function pending() as Array<Number> {
        var list = noteIds();
        var blocks = 0;
        for (var i = 0; i < list.size(); i++) {
            var m = meta(list[i]);
            blocks += (m["w"] as Number) - (m["s"] as Number);
        }
        return [list.size(), blocks];
    }

    // ---- send loop ----------------------------------------------------

    function pump() as Void {
        if (sending || waiting || rec.recording || !rec.configured()) {
            return;   // Recorder.stop() and the next app start pump again
        }
        var list = noteIds();
        if (list.size() == 0) {
            return;
        }
        var id = list[0];   // strictly oldest first
        var m = meta(id);
        var w = m["w"] as Number;
        var s = m["s"] as Number;
        if (s < w) {
            sendChunk(id, s);
        } else if (m["c"] as Boolean) {
            sendDone(id, w);
        }
    }

    function sendChunk(id as String, seq as Number) as Void {
        var data = Application.Storage.getValue(blockKey(id, seq));
        if (!(data instanceof ByteArray)) {
            markSent(id);   // missing block: skip it; the server reports the gap
            pump();
            return;
        }
        startRequest(id, seq, "chunk");
        try {
            Communications.makeWebRequest(rec.baseUrl() + "/chunk?note=" + id + "&seq=" + seq, null, {
                :method => Communications.HTTP_REQUEST_METHOD_POST,
                :headers => rec.headers("application/octet-stream"),
                :body => data,
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            }, method(:onChunkSent));
        } catch (e) {
            endRequest();
            fail(id, "Request: " + e.getErrorMessage(), null);
        }
    }

    function startRequest(id as String, seq as Number, kind as String) as Void {
        sending = true;
        curNote = id;
        curSeq = seq;
        curKind = kind;
        timer.stop();
        timer.start(method(:onReplyTimeout), timeoutMs(kind), false);
    }

    function timeoutMs(kind as String) as Number {
        return kind.equals("done") ? DONE_TIMEOUT_MS : CHUNK_TIMEOUT_MS;
    }

    function endRequest() as Void {
        timer.stop();
        sending = false;
    }

    function onReplyTimeout() as Void {
        if (!sending) {
            return;
        }
        sending = false;
        Communications.cancelAllRequests();
        fail(curNote, "No reply in " + (timeoutMs(curKind) / 1000) + " s", 0);
    }

    // A late reply, or one for a block already moved past, is ignored.
    function isStale(kind as String, data as WebData) as Boolean {
        if (!sending || !curKind.equals(kind)) {
            return true;
        }
        if (kind.equals("chunk") && data instanceof Dictionary) {
            var seq = (data as Dictionary)["seq"];
            if (seq != null && seq != curSeq) {
                return true;
            }
        }
        return false;
    }

    function onChunkSent(code as Number, data as WebData) as Void {
        if (isStale("chunk", data)) {
            return;
        }
        endRequest();
        if (code == 200) {
            Application.Storage.deleteValue(blockKey(curNote, curSeq));
            markSent(curNote);
            succeeded();
            pump();
        } else {
            fail(curNote, "Send " + code, code);
        }
        rec.refresh();
    }

    function markSent(id as String) as Void {
        var m = meta(id);
        m["s"] = (m["s"] as Number) + 1;
        touchMeta(id, m);
    }

    function sendDone(id as String, count as Number) as Void {
        startRequest(id, -1, "done");
        try {
            // POST, not GET: the simulator rejects plain-HTTP GET replies.
            Communications.makeWebRequest(rec.baseUrl() + "/done?note=" + id + "&count=" + count, null, {
                :method => Communications.HTTP_REQUEST_METHOD_POST,
                :headers => rec.headers("application/json"),
                :body => "{}",
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            }, method(:onDone));
        } catch (e) {
            endRequest();
            fail(id, "Request: " + e.getErrorMessage(), null);
        }
    }

    function onDone(code as Number, data as WebData) as Void {
        if (isStale("done", data)) {
            return;
        }
        endRequest();
        if (code == 200) {
            var line = "Saved";
            if (data instanceof Dictionary && (data as Dictionary)["line"] instanceof String) {
                line = (data as Dictionary)["line"] as String;
            }
            removeNote(curNote);
            succeeded();
            rec.noteFinished(curNote, line);
            pump();
        } else {
            // Every block was already accepted, so the audio is on the
            // server. Don't let a failing finish block newer notes forever.
            var m = meta(curNote);
            var tries = (m["d"] == null ? 0 : m["d"] as Number) + 1;
            m["d"] = tries;
            saveMeta(curNote, m);
            if (tries >= MAX_DONE_TRIES) {
                removeNote(curNote);
                rec.lastError = "Finish failed (HTTP " + code + "), note dropped";
                pump();
            } else {
                fail(curNote, "Finish " + code, code);
            }
        }
        rec.refresh();
    }

    function succeeded() as Void {
        backoffMs = BACKOFF_START_MS;
        failingSince = 0;
        rec.lastError = "";
    }

    // What the screen says about a failure: "" while it is a normal hiccup
    // that retries by itself; at once for what only the user can fix (token,
    // address); after QUIET_FAIL_MS for a link or server that stays away.
    // code: HTTP status (> 0), Connect IQ error (< 0), 0 = no reply, null = the
    // request could not be made (a bad Server URL).
    function screenMessage(code as Number?) as String {
        if (code == null) {
            return "Check the Server URL\nin the app settings";
        }
        if (code == 401 || code == 403) {
            return "Token refused\nCheck app settings";
        }
        if (code == 404) {
            return "Server URL not found\nUse the bare address";
        }
        if (code >= 400 && code < 500) {
            return "Server refused (" + code + ")";
        }
        if (System.getTimer() - failingSince < QUIET_FAIL_MS) {
            return "";
        }
        if (code == -104 || code == -101 || code == -2) {
            return "Phone not connected\nNote safe on watch";
        }
        return "No connection\nNote safe on watch";
    }

    function removeNote(id as String) as Void {
        var m = meta(id);
        var w = m["w"] as Number;
        for (var seq = 0; seq < w; seq++) {
            Application.Storage.deleteValue(blockKey(id, seq));
        }
        Application.Storage.deleteValue("m:" + id);
        metas.remove(id);
        dirty.remove(id);
        noteIds().remove(id);
        saveIds();
    }

    // Keep the data, wait, try again. Backoff doubles up to 60 s.
    function fail(id as String, why as String, code as Number?) as Void {
        var m = meta(id);
        m["f"] = (m["f"] as Number) + 1;
        saveMeta(id, m);
        if (failingSince == 0) {
            failingSince = System.getTimer();
        }
        rec.lastError = screenMessage(code);
        System.println("outbox: " + id + " " + why + ", retry in " + (backoffMs / 1000) + " s");
        waiting = true;
        timer.start(method(:retry), backoffMs, false);
        backoffMs = backoffMs * 2 > BACKOFF_MAX_MS ? BACKOFF_MAX_MS : backoffMs * 2;
        rec.refreshNow();
    }

    function retry() as Void {
        waiting = false;
        pump();
    }
}
