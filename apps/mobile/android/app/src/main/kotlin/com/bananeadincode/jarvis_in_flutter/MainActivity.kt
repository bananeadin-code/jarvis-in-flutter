package com.bananeadincode.jarvis_in_flutter

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterFragmentActivity() {
    private val launcher by lazy { LauncherController(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        launcher.handle(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        launcher.handle(intent)
    }

    override fun onStop() {
        launcher.onStop()
        super.onStop()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MediaHostApi.setUp(
            flutterEngine.dartExecutor.binaryMessenger,
            MediaController(applicationContext),
        )
        NotificationsHostApi.setUp(
            flutterEngine.dartExecutor.binaryMessenger,
            NotificationsController(applicationContext),
        )
        SystemHostApi.setUp(
            flutterEngine.dartExecutor.binaryMessenger,
            SystemController(applicationContext),
        )
        DeviceHostApi.setUp(
            flutterEngine.dartExecutor.binaryMessenger,
            DeviceController(applicationContext),
        )
        CommsHostApi.setUp(
            flutterEngine.dartExecutor.binaryMessenger,
            CommsController(applicationContext, this),
        )
        AssistHostApi.setUp(
            flutterEngine.dartExecutor.binaryMessenger,
            AssistController(applicationContext),
        )
        SpeechHostApi.setUp(
            flutterEngine.dartExecutor.binaryMessenger,
            SpeechController(
                applicationContext,
                this,
                SpeechEvents(flutterEngine.dartExecutor.binaryMessenger),
            ),
        )
        LauncherHostApi.setUp(flutterEngine.dartExecutor.binaryMessenger, launcher)
    }
}
