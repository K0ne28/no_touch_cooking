package com.example.no_touch_cooking

import com.example.no_touch_cooking.vision.CameraPreviewFactory
import com.example.no_touch_cooking.vision.VisionController
import com.example.no_touch_cooking.voice.SpeechController
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var visionController: VisionController? = null
    private var speechController: SpeechController? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val controller = VisionController(this, flutterEngine.dartExecutor.binaryMessenger)
        visionController = controller
        speechController = SpeechController(this, flutterEngine.dartExecutor.binaryMessenger)
        flutterEngine.platformViewsController.registry
            .registerViewFactory(CameraPreviewFactory.VIEW_TYPE, CameraPreviewFactory(controller))
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (visionController?.onRequestPermissionsResult(requestCode, grantResults) == true) return
        if (speechController?.onRequestPermissionsResult(requestCode, grantResults) == true) return
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        visionController?.dispose()
        visionController = null
        speechController?.dispose()
        speechController = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
