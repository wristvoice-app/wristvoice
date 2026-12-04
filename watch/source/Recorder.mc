import Toybox.Application;
import Toybox.Attention;
import Toybox.Audio;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Math;
import Toybox.PersistedContent;
import Toybox.System;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

// Everything a web request callback may receive.
typedef WebData as Null or ByteArray or Dictionary or String or PersistedContent.Iterator;

// Records Ogg/Opus audio. Every block goes to the on-watch outbox first
// (Outbox.mc), which sends it when it can. Recording never depends on the
// phone being in range; the limit is app storage (~10 MB, ~45 min of audio).
class Recorder {
    const WINDOW_SIZE = 4096;   // bytes per capture piece
    // Capture pieces are joined into blocks of 12-16 KB before they go to the
    // outbox: on a real watch upload time is per request, not per byte (~1
    // request a second), and 32 KB blocks ran out of memory. Joined Ogg pages
    // stay a valid stream. If the app dies mid-note, up to ~3 s held here are
    // lost.
    const BLOCK_FLUSH_AT = 12288;
    var pendingBlock as ByteArray? = null;

    var view as MainView?;
    var outbox as Outbox;

    var recording = false;
    var noteId = "";
    var shownAt = 0;       // when the main screen was last shown
    var lastInputAt = 0;   // last button press or tap
    var startAt = 0;       // when the current recording started
    var stopAt = 0;
    var tick as Timer.Timer?;

    var lastError = "";
    var statusLine = "Press START to record";
    var serverLine = "";

    const REDRAW_MIN_MS = 1000;
    var lastDrawAt = 0;

    function initialize() {
        lastInputAt = System.getTimer();   // opening the app counts as input
        outbox = new Outbox(self);
        outbox.closeInterrupted();
        var p = outbox.pending();
        if (p[0] > 0) {
            statusLine = "Resuming " + p[0] + " note(s)";
        }
        if (!configured()) {
            statusLine = "Set the server URL in Connect IQ";
        }
        outbox.pump();   // resume anything left from a previous run
    }

    function setView(v as MainView) as Void {
        view = v;
    }

    // ---- settings -----------------------------------------------------

    function baseUrl() as String {
        var u = Application.Properties.getValue("serverUrl");
        if (!(u instanceof String)) {
            return "";
        }
        var s = u as String;
        // Accept a trailing slash in the setting.
        while (s.length() > 0 && s.substring(s.length() - 1, s.length()).equals("/")) {
            s = s.substring(0, s.length() - 1) as String;
        }
        return s;
    }

    function token() as String {
        var t = Application.Properties.getValue("token");
        return t == null ? "" : t as String;
    }

    function configured() as Boolean {
        return baseUrl().length() > 0;
    }

    // contentType "" leaves Content-Type out: a GET with one is refused on the
    // watch with -200 (invalid header fields), though the simulator allows it.
    function headers(contentType as String) as Dictionary {
        var h = {"X-Utc-Offset" => (System.getClockTime().timeZoneOffset / 60).toString()};
        if (contentType.length() > 0) {
            h["Content-Type"] = contentType;
        }
        if (token().length() > 0) {
            h["Authorization"] = "Bearer " + token();
        }
        return h;
    }

    function recordOnOpen() as Boolean {
        var v = Application.Storage.getValue("recordOnOpen");
        return v != null && (v as Boolean);
    }

    function toggleRecordOnOpen() as Void {
        Application.Storage.setValue("recordOnOpen", !recordOnOpen());
    }

    // Room left in app storage, in minutes of audio. There is no free-space
    // call: the quota measured in the simulator is 9.9 MB. If the estimate is
    // off, a full store still stops the recording cleanly.
    const QUOTA_BYTES = 9900000;
    const BLOCK_BYTES_AVG = 14336;
    const AUDIO_BYTES_PER_S = 3700;

    function roomMinutes(waitingBlocks as Number) as Number {
        var used = waitingBlocks * BLOCK_BYTES_AVG;
        if (pendingBlock != null) {
            used += (pendingBlock as ByteArray).size();
        }
        var left = QUOTA_BYTES - used;
        return left > 0 ? left / AUDIO_BYTES_PER_S / 60 : 0;
    }

    // ---- launch behaviour ---------------------------------------------

    var autoStarted = false;
    var autoTimer as Timer.Timer?;

    function maybeAutoRun() as Void {
        if (autoStarted) {
            return;
        }
        if (recordOnOpen()) {
            autoStarted = true;
            start();
            return;
        }
        var on = Application.Properties.getValue("autoTest");
        if (on != null && (on as Boolean)) {
            // Developer self-test: record 10 s, then send.
            autoStarted = true;
            start();
            if (recording) {
                autoTimer = new Timer.Timer();
                (autoTimer as Timer.Timer).start(method(:stopIfRecording), 10000, false);
            }
        }
    }

    // ---- screen -------------------------------------------------------

    function refresh() as Void {
        var now = System.getTimer();
        if (now - lastDrawAt >= REDRAW_MIN_MS) {
            lastDrawAt = now;
            WatchUi.requestUpdate();
        }
    }

    function refreshNow() as Void {
        lastDrawAt = System.getTimer();
        WatchUi.requestUpdate();
    }

    function buzz(pulses as Number) as Void {
        if (Attention has :vibrate) {
            var p = [] as Array<Attention.VibeProfile>;
            for (var i = 0; i < pulses; i++) {
                if (i > 0) {
                    p.add(new Attention.VibeProfile(0, 200));
                }
                p.add(new Attention.VibeProfile(100, 300));
            }
            Attention.vibrate(p);
        }
    }

    // ---- recording ----------------------------------------------------

    function start() as Void {
        if (!configured()) {
            statusLine = "Set the server URL in Connect IQ";
            refreshNow();
            // Recording still works: notes wait on the watch until a URL is set.
        }
        var fmt = {
            :containerFormat => Audio.CONTAINER_OGG,
            :codec => Audio.CODEC_OPUS,
            :frequency => Audio.FREQ_16_KHZ,
            :channels => Audio.CHANNEL_MONO
        };
        try {
            if (!Audio.Capture.isFormatSupported(fmt)) {
                statusLine = "Ogg/Opus 16 kHz not supported";
                refreshNow();
                return;
            }
            Audio.Capture.initializeAudioCapture(self, {
                :format => fmt,
                :windowSize => WINDOW_SIZE,
                :windowFilledBehavior => Audio.Capture.WINDOW_FILLED_CONTINUE,
                :filters => [Audio.Capture.FILTER_NREC]   // noise reduction; also lifts the level
            });
            // Note id: start time in Unix seconds, a dash, a random number.
            noteId = Time.now().value().toString() + "-" + (Math.rand() % 10000).toString();
            stopAt = 0;
            serverLine = "";
            lastError = "";
            pendingBlock = null;
            outbox.openNote(noteId);
            Audio.Capture.start();
            recording = true;
            statusLine = "Recording...";
            startAt = System.getTimer();
            tick = new Timer.Timer();
            (tick as Timer.Timer).start(method(:onTick), 1000, true);
            buzz(1);
        } catch (e) {
            statusLine = "Start failed: " + e.getErrorMessage();
        }
        refreshNow();
    }

    function onTick() as Void {
        if (recording) {
            refreshNow();
        } else {
            stopTick();
        }
    }

    function stopTick() as Void {
        if (tick != null) {
            (tick as Timer.Timer).stop();
            tick = null;
        }
    }

    function stop() as Void {
        stopTick();
        try {
            Audio.Capture.stop();   // flushes remaining data, then onComplete
        } catch (e) {
            lastError = "stop: " + e.getErrorMessage();
        }
        recording = false;
        stopAt = System.getTimer();
        statusLine = configured() ? "Saved, sending..." : "Saved on the watch";
        buzz(2);
        outbox.pump();   // the outbox waits while recording; send now
        refreshNow();
    }

    function stopIfRecording() as Void {
        if (recording) {
            stop();
        }
    }

    // ---- Audio.Capture callbacks --------------------------------------

    function onData(audioData as ByteArray) as Void {
        if (pendingBlock == null) {
            pendingBlock = []b;   // own copy: don't hold on to the capture buffer
        }
        (pendingBlock as ByteArray).addAll(audioData);
        if ((pendingBlock as ByteArray).size() >= BLOCK_FLUSH_AT) {
            if (!flushBlock()) {
                lastError = "Storage full, recording stopped";
                stop();
            }
        }
        refresh();
    }

    function onError(error as Audio.Capture.Error) as Void {
        lastError = "Capture error " + error;
        recording = false;
        stopTick();
        if (stopAt == 0) {
            stopAt = System.getTimer();
        }
        flushBlock();
        outbox.closeNote(noteId);
        refreshNow();
    }

    function onComplete() as Void {
        flushBlock();   // the last, partly filled block
        outbox.closeNote(noteId);
        refreshNow();
    }

    // Hand the joined block to the outbox. False when storage is full.
    function flushBlock() as Boolean {
        var block = pendingBlock;
        pendingBlock = null;
        if (block == null || block.size() == 0) {
            return true;
        }
        return outbox.append(noteId, block);
    }

    // Called by the outbox when the server has confirmed a whole note.
    function noteFinished(id as String, line as String) as Void {
        serverLine = line;
        if (!recording) {
            var p = outbox.pending();
            statusLine = p[0] > 0 ? ("Sending " + p[0] + " more note(s)") : "Press START to record";
        }
        refreshNow();
    }

    // ---- connection test ----------------------------------------------

    function ping() as Void {
        if (!configured()) {
            serverLine = "No server URL set";
            refreshNow();
            return;
        }
        Application.Storage.setValue("pingT0", System.getTimer());
        serverLine = "Testing...";
        refreshNow();
        Communications.makeWebRequest(baseUrl() + "/ping", null, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => headers(""),
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, method(:onPing));
    }

    function onPing(code as Number, data as WebData) as Void {
        var t0 = Application.Storage.getValue("pingT0") as Number;
        var ms = System.getTimer() - t0;
        if (code == 200) {
            serverLine = "Connected, " + ms + " ms";
        } else if (code == 401 || code == 403) {
            serverLine = "Token refused (HTTP " + code + ")";
        } else {
            serverLine = "No connection (" + code + ")";
        }
        refreshNow();
    }
}
