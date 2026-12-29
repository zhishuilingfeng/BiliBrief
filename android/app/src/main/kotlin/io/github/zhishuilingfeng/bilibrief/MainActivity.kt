package io.github.zhishuilingfeng.bilibrief

import io.flutter.embedding.android.FlutterActivity

import android.content.Intent
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private fun shared(intent: Intent?) = if (intent?.action == Intent.ACTION_SEND &&
        intent.type == "text/plain") intent.getStringExtra(Intent.EXTRA_TEXT)?.take(4096) else null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        shared(intent)?.let { channel?.invokeMethod("shared", it) }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "io.github.zhishuilingfeng.bilibrief/device")
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "shared" -> result.success(shared(intent))
                "decode" -> {
                    val input = call.argument<String>("input")!!
                    val output = call.argument<String>("output")!!
                    val stop = call.argument<String>("stop")!!
                    Thread {
                        val value = try { Audio.decode(input, output, stop) } catch (_: Exception) { 0 }
                        runOnUiThread { result.success(value) }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
    }
}
