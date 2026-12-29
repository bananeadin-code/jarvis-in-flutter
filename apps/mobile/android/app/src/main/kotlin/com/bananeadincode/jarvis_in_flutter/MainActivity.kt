package com.bananeadincode.jarvis_in_flutter

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterFragmentActivity() {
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
    }
}
