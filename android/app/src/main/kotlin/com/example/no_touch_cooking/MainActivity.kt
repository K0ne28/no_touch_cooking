package com.example.no_touch_cooking

import com.example.no_touch_cooking.vision.CameraPreviewFactory
import com.example.no_touch_cooking.vision.VisionController
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var visionController: VisionController? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val controller = VisionController(this, flutterEngine.dartExecutor.binaryMessenger)
        visionController = controller
        flutterEngine.platformViewsController.registry
            .registerViewFactory(CameraPreviewFactory.VIEW_TYPE, CameraPreviewFactory(controller))
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (visionController?.onRequestPermissionsResult(requestCode, grantResults) != true) {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        visionController?.dispose()
        visionController = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
