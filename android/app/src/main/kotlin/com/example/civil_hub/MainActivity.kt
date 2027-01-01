package com.example.civil_hub

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.content.Intent

class MainActivity : FlutterActivity() {
    private val plans by lazy { PlanBridge(this) }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "civilhub/cutting")
            .setMethodCallHandler(plans::handle)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == PlanBridge.SAVE) plans.download(resultCode, data?.data)
        else super.onActivityResult(requestCode, resultCode, data)
    }
}
