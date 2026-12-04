import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

class MainView extends WatchUi.View {
    var rec as Recorder;

    function initialize(recorder as Recorder) {
        View.initialize();
        rec = recorder;
    }

    function onShow() as Void {
        // The press that opened the app or closed the menu must not also
        // start a note; onShow also runs when the screen wakes, so it is not
        // counted as input.
        rec.shownAt = System.getTimer();
        rec.maybeAutoRun();
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var small = Graphics.FONT_XTINY;
        var sh = dc.getFontHeight(small);
        var p = rec.outbox.pending();
        var room = rec.roomMinutes(p[1]);
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        if (rec.recording) {
            var secs = (System.getTimer() - rec.startAt) / 1000;
            var big = Graphics.FONT_NUMBER_MEDIUM;
            var bh = dc.getFontHeight(big);
            var clock = (secs / 60) + ":" + (secs % 60).format("%02d");
            var cw = dc.getTextWidthInPixels(clock, big);
            // Centre the dot and the clock together: the dot (sh wide) sits
            // sh/2 left of the clock, so the clock moves right by half of that.
            var clockX = cx + sh * 3 / 4;
            dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(clockX - cw / 2 - sh, h / 2, sh / 2);
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(clockX, h / 2, big, clock, center);
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h / 2 + bh / 2 + sh, small, "STOP to save", center);
            if (room < 5) {
                dc.setColor(Graphics.COLOR_ORANGE, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, h * 3 / 10, small, "Only ~" + room + " min of room", center);
            }
        } else {
            var mid = Graphics.FONT_MEDIUM;
            var mh = dc.getFontHeight(mid);
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h / 2 - mh / 2, mid, rec.configured() ? "Ready" : "Set up", center);
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h / 2 + sh, small, rec.statusLine, center);

            dc.setColor(room < 5 ? Graphics.COLOR_ORANGE : Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h * 3 / 10, small, room < 5 ? "Only ~" + room + " min of room" : "Room for ~" + room + " min", center);

            // An error takes the sending line's place (it already says the
            // note is safe), so the sending and server lines show only
            // without one.
            var y = h / 2 + sh * 2 + 4;
            if (rec.lastError.length() == 0) {
                if (p[0] > 0) {
                    dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_TRANSPARENT);
                    dc.drawText(cx, y, small, "Sending " + p[0] + (p[0] == 1 ? " note" : " notes") + "...", center);
                } else if (rec.serverLine.length() > 0) {
                    dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
                    dc.drawText(cx, y, small, rec.serverLine, center);
                }
            }
        }
        if (rec.lastError.length() > 0) {
            // Top-anchored so a second line goes down: below the hint while
            // recording, in the sending line's place otherwise.
            var ey = rec.recording ? h * 3 / 4 - sh / 2 : h / 2 + sh * 2 + 4 - sh / 2;
            dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, ey, small, rec.lastError, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }
}

class MainDelegate extends WatchUi.BehaviorDelegate {
    var rec as Recorder;
    // START acts only on a deliberate press:
    //  - a press that opened the app or closed the menu reaches the app too:
    //    ignore START for GUARD_MS after the screen is shown, and act on the
    //    START key only when its press was also seen here;
    //  - a press meant to wake a dimmed screen must not start a note: after
    //    WAKE_AFTER_MS without input, the first START only wakes the screen.
    //    STOP always works in one press.
    const GUARD_MS = 1000;
    const WAKE_AFTER_MS = 10000;
    var enterPressSeen = false;
    var keyPressedWorks = false;
    var idleAtPress = 0;
    var pressAt = 0;

    function initialize(recorder as Recorder) {
        BehaviorDelegate.initialize();
        rec = recorder;
    }

    function onKeyPressed(evt as WatchUi.KeyEvent) as Boolean {
        var now = System.getTimer();
        keyPressedWorks = true;
        if (evt.getKey() == WatchUi.KEY_ENTER) {
            // The press that wakes a dark screen can arrive twice: measure
            // idle time once per press.
            if (!enterPressSeen || now - pressAt > 2000) {
                enterPressSeen = true;
                pressAt = now;
                idleAtPress = now - rec.lastInputAt;
            }
            return false;
        }
        rec.lastInputAt = now;
        return false;
    }

    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        if (evt.getKey() != WatchUi.KEY_ENTER) {
            return false;
        }
        if (rec.recording) {
            enterPressSeen = false;
            rec.lastInputAt = System.getTimer();
            rec.stop();
            return true;
        }
        if (keyPressedWorks && !enterPressSeen) {
            return true;   // the press came before the app was showing
        }
        var idle = enterPressSeen ? idleAtPress : System.getTimer() - rec.lastInputAt;
        enterPressSeen = false;
        rec.lastInputAt = System.getTimer();
        startPress(idle);
        return true;
    }

    function onSelect() as Boolean {
        var now = System.getTimer();
        var idle = now - rec.lastInputAt;
        rec.lastInputAt = now;
        startPress(idle);
        return true;
    }

    function startPress(idleMs as Number) as Void {
        var now = System.getTimer();
        if (rec.recording) {
            rec.stop();
            return;
        }
        if (now - rec.shownAt < GUARD_MS) {
            return;
        }
        if (idleMs > WAKE_AFTER_MS) {
            rec.statusLine = "Press START again to record";
            rec.refreshNow();
            return;
        }
        rec.start();
    }

    // Hold UP (menu)
    function onMenu() as Boolean {
        rec.lastInputAt = System.getTimer();
        var menu = new WatchUi.Menu2({:title => "WristVoice"});
        menu.addItem(new WatchUi.MenuItem("Record on open", rec.recordOnOpen() ? "on" : "off", :recOpen, null));
        menu.addItem(new WatchUi.MenuItem("Test connection", null, :ping, null));
        WatchUi.pushView(menu, new MainMenuDelegate(rec), WatchUi.SLIDE_UP);
        return true;
    }
}

class MainMenuDelegate extends WatchUi.Menu2InputDelegate {
    var rec as Recorder;

    function initialize(recorder as Recorder) {
        Menu2InputDelegate.initialize();
        rec = recorder;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        rec.lastInputAt = System.getTimer();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (id == :ping) {
            rec.ping();
        } else if (id == :recOpen) {
            rec.toggleRecordOnOpen();
        }
        rec.refresh();
    }

    function onBack() as Void {
        rec.lastInputAt = System.getTimer();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}
