import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Voice notes from the wrist to a server you choose.
// START records Ogg/Opus; STOP saves it to the watch; the outbox then sends it
// through the phone to the URL in the app's settings. See PROTOCOL.md.
(:glance)
class VoiceApp extends Application.AppBase {
    var recorder as Recorder?;

    function initialize() {
        AppBase.initialize();
    }

    // The glance (watch face, then DOWN): START on it opens the app; with
    // "Record on open" on, that starts a note at once.
    (:glance)
    function getGlanceView() {
        return [new VoiceGlanceView()];
    }

    function getInitialView() {
        recorder = new Recorder();
        var view = new MainView(recorder);
        recorder.setView(view);
        return [view, new MainDelegate(recorder)];
    }

    function onStop(state as Dictionary?) as Void {
        if (recorder != null) {
            recorder.stopIfRecording();
            recorder.outbox.flush();   // save counters kept in memory
        }
    }
}

(:glance)
class VoiceGlanceView extends WatchUi.GlanceView {
    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc as Dc) as Void {
        var h = dc.getHeight();
        var left = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        // The system already shows the launcher icon next to the glance, so
        // the glance is text only. Draw each line in the largest font that
        // fits. On round watches the screen edge also cuts into the glance's
        // right end near the top of the screen, so keep a margin of a tenth
        // of the width there.
        var x = h / 6;   // clear of the system's divider at the left edge
        var room = dc.getWidth() - x - 4;
        if (System.getDeviceSettings().screenShape == System.SCREEN_SHAPE_ROUND) {
            room -= dc.getWidth() / 10;
        }
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var title = "WristVoice";
        dc.drawText(x, h / 3, fitFont(dc, title, room), title, left);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        var on = Application.Storage.getValue("recordOnOpen");
        var hint = (on != null && (on as Boolean)) ? "Press START to record" : "Press START";
        dc.drawText(x, h * 2 / 3, fitFont(dc, hint, room), hint, left);
    }

    function fitFont(dc as Dc, text as String, room as Number) as Graphics.FontDefinition {
        var fonts = [Graphics.FONT_GLANCE, Graphics.FONT_XTINY] as Array<Graphics.FontDefinition>;
        for (var i = 0; i < fonts.size() - 1; i++) {
            if (dc.getTextWidthInPixels(text, fonts[i]) <= room) {
                return fonts[i];
            }
        }
        return fonts[fonts.size() - 1];
    }
}
