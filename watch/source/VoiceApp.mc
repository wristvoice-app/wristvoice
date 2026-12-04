import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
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
        var r = h / 6;
        dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(r + 2, h / 2, r);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(r * 2 + 12, h / 3, Graphics.FONT_GLANCE, "WRISTVOICE", left);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        var on = Application.Storage.getValue("recordOnOpen");
        dc.drawText(r * 2 + 12, h * 2 / 3, Graphics.FONT_GLANCE,
            (on != null && (on as Boolean)) ? "START to record" : "START to open", left);
    }
}
