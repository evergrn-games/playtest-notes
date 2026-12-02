package com.evergrn.playtestnotes;

import android.util.Log;

import androidx.annotation.NonNull;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;
import org.vosk.LibVosk;
import org.vosk.LogLevel;
import org.vosk.Model;
import org.vosk.Recognizer;
import org.vosk.android.RecognitionListener;
import org.vosk.android.SpeechService;
import org.vosk.android.StorageService;

import java.io.IOException;
import java.util.HashSet;
import java.util.Set;

/**
 * Playtest Notes speech: offline speech-to-text (Vosk) for Godot games on Android / Quest.
 * From Godot (singleton "PlaytestNotesSpeech"): load_model() -> "ready"; listen() -> "partial" /
 * "result" (Vosk JSON strings); stop().
 */
public class PlaytestNotesSpeech extends GodotPlugin implements RecognitionListener {
    private static final String TAG = "PlaytestNotesSpeech";
    private static final float RATE = 16000.0f;
    private Model model;
    private SpeechService service;

    public PlaytestNotesSpeech(Godot godot) {
        super(godot);
        LibVosk.setLogLevel(LogLevel.WARNINGS);
    }

    @NonNull
    @Override
    public String getPluginName() {
        return "PlaytestNotesSpeech";
    }

    @NonNull
    @Override
    public Set<SignalInfo> getPluginSignals() {
        Set<SignalInfo> s = new HashSet<>();
        s.add(new SignalInfo("ready"));
        s.add(new SignalInfo("partial", String.class));
        s.add(new SignalInfo("result", String.class));
        s.add(new SignalInfo("error", String.class));
        return s;
    }

    /** Copies the model out of the APK (first run only) and loads it. Emits "ready". */
    @UsedByGodot
    public void load_model() {
        if (model != null) {
            emitSignal("ready");
            return;
        }
        StorageService.unpack(getActivity(), "playtest-notes-model", "playtest-notes-model",
                (m) -> {
                    model = m;
                    Log.i(TAG, "model ready");
                    emitSignal("ready");
                },
                (e) -> {
                    Log.e(TAG, "model failed", e);
                    emitSignal("error", "model: " + e.getMessage());
                });
    }

    /** Start listening to the microphone for free speech. */
    @UsedByGodot
    public void listen() {
        if (model == null) {
            emitSignal("error", "no model yet");
            return;
        }
        stop();
        try {
            Recognizer rec = new Recognizer(model, RATE);
            service = new SpeechService(rec, RATE);
            service.startListening(this);
            Log.i(TAG, "listening");
        } catch (IOException e) {
            Log.e(TAG, "listen failed", e);
            emitSignal("error", "listen: " + e.getMessage());
        }
    }

    /** Stop listening and let go of the microphone. */
    @UsedByGodot
    public void stop() {
        if (service != null) {
            service.stop();
            service.shutdown();
            service = null;
        }
    }

    @Override
    public void onPartialResult(String hypothesis) {
        emitSignal("partial", hypothesis);
    }

    @Override
    public void onResult(String hypothesis) {
        emitSignal("result", hypothesis);
    }

    @Override
    public void onFinalResult(String hypothesis) {
        emitSignal("result", hypothesis);
    }

    @Override
    public void onError(Exception e) {
        Log.e(TAG, "recognition error", e);
        emitSignal("error", String.valueOf(e.getMessage()));
    }

    @Override
    public void onTimeout() {
    }
}
