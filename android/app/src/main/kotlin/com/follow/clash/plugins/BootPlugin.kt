package com.follow.clash.plugins

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.VpnService
import com.follow.clash.BootReceiver
import com.follow.clash.common.Components
import com.follow.clash.invokeMethodOnMainThread
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

class BootPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    ActivityAware,
    PluginRegistry.NewIntentListener {

    private lateinit var context: Context
    private lateinit var methodChannel: MethodChannel
    private var activityBinding: ActivityPluginBinding? = null

    private val activity: Activity?
        get() = activityBinding?.activity

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        methodChannel = MethodChannel(binding.binaryMessenger, "${Components.PACKAGE_NAME}/boot")
        methodChannel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel.setMethodCallHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isVpnPermissionGranted" ->
                result.success(VpnService.prepare(context) == null)
            "consumeAutoConnectRequest" -> result.success(consumeRequest())
            else -> result.notImplemented()
        }
    }

    override fun onNewIntent(intent: Intent): Boolean {
        if (!intent.getBooleanExtra(BootReceiver.EXTRA_AUTO_CONNECT, false)) {
            return false
        }
        intent.removeExtra(BootReceiver.EXTRA_AUTO_CONNECT)
        methodChannel.invokeMethodOnMainThread("autoConnectRequested")
        return true
    }

    private fun consumeRequest(): Boolean {
        val intent = activity?.intent ?: return false
        val requested = intent.getBooleanExtra(BootReceiver.EXTRA_AUTO_CONNECT, false)
        if (requested) {
            intent.removeExtra(BootReceiver.EXTRA_AUTO_CONNECT)
        }
        return requested
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addOnNewIntentListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        detachFromActivity()
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        onAttachedToActivity(binding)
    }

    override fun onDetachedFromActivity() {
        detachFromActivity()
    }

    private fun detachFromActivity() {
        activityBinding?.removeOnNewIntentListener(this)
        activityBinding = null
    }
}
