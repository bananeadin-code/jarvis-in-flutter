package com.bananeadincode.jarvis_in_flutter

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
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
    }
}