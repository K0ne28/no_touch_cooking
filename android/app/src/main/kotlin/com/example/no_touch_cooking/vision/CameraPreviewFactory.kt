package com.example.no_touch_cooking.vision

import android.content.Context
import android.view.View
import androidx.camera.view.PreviewView
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class CameraPreviewFactory(
    private val controller: VisionController,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {

    companion object {
        const val VIEW_TYPE = "no_touch_cooking/camera_preview"
    }

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val previewView = PreviewView(context).apply {
            // TextureView-Modus, damit Flutter-Widgets darüber gezeichnet werden können.
            implementationMode = PreviewView.ImplementationMode.COMPATIBLE
            // Muss zur Koordinatenumrechnung des Flutter-Overlays passen.
            scaleType = PreviewView.ScaleType.FIT_CENTER
        }
        controller.attachPreview(previewView)
        return object : PlatformView {
            override fun getView(): View = previewView
            override fun dispose() = controller.detachPreview(previewView)
        }
    }
}
