package kg.safetoo

import android.Manifest
import android.bluetooth.BluetoothManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.nearby.Nearby
import com.google.android.gms.nearby.connection.AdvertisingOptions
import com.google.android.gms.nearby.connection.ConnectionInfo
import com.google.android.gms.nearby.connection.ConnectionLifecycleCallback
import com.google.android.gms.nearby.connection.ConnectionResolution
import com.google.android.gms.nearby.connection.ConnectionsClient
import com.google.android.gms.nearby.connection.DiscoveredEndpointInfo
import com.google.android.gms.nearby.connection.DiscoveryOptions
import com.google.android.gms.nearby.connection.EndpointDiscoveryCallback
import com.google.android.gms.nearby.connection.Payload
import com.google.android.gms.nearby.connection.PayloadCallback
import com.google.android.gms.nearby.connection.PayloadTransferUpdate
import com.google.android.gms.nearby.connection.Strategy
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Battery level, the dialer, SMS, an alarm sound and SafeMesh.
 *
 * SafeMesh uses Google Nearby Connections. Nothing connects by itself: the
 * user picks a phone, both phones show the same 4-digit code, and both users
 * must accept before any message can pass.
 */
class MainActivity : FlutterActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private val alarmHandler = Handler(Looper.getMainLooper())
    private var events: EventChannel.EventSink? = null
    private var permissionResult: MethodChannel.Result? = null
    private var ringtone: Ringtone? = null

    private var running = false
    private var myName = ""

    /** Endpoint id to the name the other phone advertises. */
    private val names = HashMap<String, String>()

    private val client: ConnectionsClient by lazy { Nearby.getConnectionsClient(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "safetoo/native").setMethodCallHandler(::onCall)
        EventChannel(messenger, "safetoo/mesh_events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
                    events = sink
                }

                override fun onCancel(arguments: Any?) {
                    events = null
                }
            }
        )
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id") ?: ""
        when (call.method) {
            "battery" -> {
                val manager = getSystemService(Context.BATTERY_SERVICE) as BatteryManager
                result.success(manager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY))
            }
            "dial" -> {
                val uri = Uri.fromParts("tel", call.argument<String>("number") ?: "", null)
                result.success(open(Intent(Intent.ACTION_DIAL, uri)))
            }
            "sms" -> {
                val uri = Uri.fromParts("smsto", call.argument<String>("number") ?: "", null)
                val intent = Intent(Intent.ACTION_SENDTO, uri)
                intent.putExtra("sms_body", call.argument<String>("body") ?: "")
                result.success(open(intent))
            }
            "alarm" -> {
                playAlarm()
                result.success(null)
            }
            "meshStatus" -> result.success(
                mapOf("bluetooth" to bluetoothOn(), "playServices" to playServicesOk())
            )
            "openBluetoothSettings" -> result.success(open(Intent(Settings.ACTION_BLUETOOTH_SETTINGS)))
            "meshPermissions" -> askMeshPermissions(result)
            "meshStart" -> startMesh(call.argument<String>("name") ?: "SafeToo", result)
            "meshStop" -> {
                stopMesh()
                result.success(null)
            }
            "meshConnect" -> client.requestConnection(myName, id, connectionCallback)
                .addOnSuccessListener { result.success(true) }
                .addOnFailureListener { result.success(false) }
            "meshAccept" -> client.acceptConnection(id, payloadCallback)
                .addOnSuccessListener { result.success(true) }
                .addOnFailureListener { result.success(false) }
            "meshReject" -> client.rejectConnection(id)
                .addOnSuccessListener { result.success(true) }
                .addOnFailureListener { result.success(false) }
            "meshDisconnect" -> {
                client.disconnectFromEndpoint(id)
                emit("disconnected", id)
                result.success(null)
            }
            "meshSend" -> {
                val text = call.argument<String>("text") ?: ""
                client.sendPayload(id, Payload.fromBytes(text.toByteArray(Charsets.UTF_8)))
                    .addOnSuccessListener { result.success(true) }
                    .addOnFailureListener { result.success(false) }
            }
            else -> result.notImplemented()
        }
    }

    private fun open(intent: Intent): Boolean = try {
        startActivity(intent)
        true
    } catch (e: ActivityNotFoundException) {
        false
    }

    /** Null when the phone does not let the app read it. */
    private fun bluetoothOn(): Boolean? = try {
        val manager = getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager?
        manager?.adapter?.isEnabled
    } catch (e: SecurityException) {
        null
    }

    private fun playServicesOk(): Boolean =
        GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(this) ==
            ConnectionResult.SUCCESS

    /** A short alarm when an SOS arrives. */
    private fun playAlarm() {
        try {
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            ringtone?.stop()
            ringtone = RingtoneManager.getRingtone(this, uri)
            ringtone?.play()
            alarmHandler.removeCallbacksAndMessages(null)
            alarmHandler.postDelayed({ ringtone?.stop() }, ALARM_MS)
        } catch (e: Exception) {
            // The visual alert is still shown.
        }
    }

    private fun missingPermissions(): Array<String> {
        val needed = mutableListOf(
            Manifest.permission.ACCESS_FINE_LOCATION,
            Manifest.permission.ACCESS_COARSE_LOCATION
        )
        if (Build.VERSION.SDK_INT >= 31) {
            needed.add(Manifest.permission.BLUETOOTH_ADVERTISE)
            needed.add(Manifest.permission.BLUETOOTH_CONNECT)
            needed.add(Manifest.permission.BLUETOOTH_SCAN)
        }
        if (Build.VERSION.SDK_INT >= 33) {
            needed.add(Manifest.permission.NEARBY_WIFI_DEVICES)
        }
        return needed
            .filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
            .toTypedArray()
    }

    private fun askMeshPermissions(result: MethodChannel.Result) {
        val missing = missingPermissions()
        if (missing.isEmpty()) {
            result.success(true)
            return
        }
        permissionResult?.success(false)
        permissionResult = result
        requestPermissions(missing, PERMISSION_REQUEST)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == PERMISSION_REQUEST) {
            permissionResult?.success(missingPermissions().isEmpty())
            permissionResult = null
        }
    }

    private fun emit(
        event: String,
        id: String = "",
        text: String = "",
        code: String = "",
        incoming: Boolean = false
    ) {
        handler.post {
            events?.success(
                mapOf(
                    "event" to event,
                    "id" to id,
                    "text" to text,
                    "code" to code,
                    "incoming" to incoming
                )
            )
        }
    }

    private fun startMesh(name: String, result: MethodChannel.Result) {
        if (running) stopMesh()
        myName = name
        running = true
        val advertising = AdvertisingOptions.Builder().setStrategy(Strategy.P2P_CLUSTER).build()
        val discovery = DiscoveryOptions.Builder().setStrategy(Strategy.P2P_CLUSTER).build()
        client.startAdvertising(name, SERVICE, connectionCallback, advertising)
            .continueWithTask { advertised ->
                if (!advertised.isSuccessful) throw advertised.exception ?: Exception("advertising")
                client.startDiscovery(SERVICE, discoveryCallback, discovery)
            }
            .addOnSuccessListener { result.success(null) }
            .addOnFailureListener { e ->
                stopMesh()
                result.error("mesh", e.message, null)
            }
    }

    private fun stopMesh() {
        running = false
        client.stopAdvertising()
        client.stopDiscovery()
        client.stopAllEndpoints()
        names.clear()
    }

    private val discoveryCallback = object : EndpointDiscoveryCallback() {
        override fun onEndpointFound(id: String, info: DiscoveredEndpointInfo) {
            names[id] = info.endpointName
            emit("found", id, info.endpointName)
        }

        override fun onEndpointLost(id: String) {
            emit("lost", id)
        }
    }

    private val connectionCallback = object : ConnectionLifecycleCallback() {
        override fun onConnectionInitiated(id: String, info: ConnectionInfo) {
            names[id] = info.endpointName
            emit(
                "request",
                id,
                info.endpointName,
                info.authenticationDigits ?: "",
                info.isIncomingConnection
            )
        }

        override fun onConnectionResult(id: String, resolution: ConnectionResolution) {
            if (resolution.status.isSuccess) {
                emit("connected", id, names[id] ?: "")
            } else {
                emit("rejected", id, names[id] ?: "")
            }
        }

        override fun onDisconnected(id: String) {
            emit("disconnected", id)
        }
    }

    private val payloadCallback = object : PayloadCallback() {
        override fun onPayloadReceived(id: String, payload: Payload) {
            val bytes = payload.asBytes() ?: return
            if (bytes.size <= MAX_BYTES) emit("message", id, String(bytes, Charsets.UTF_8))
        }

        override fun onPayloadTransferUpdate(id: String, update: PayloadTransferUpdate) = Unit
    }

    override fun onDestroy() {
        if (running) stopMesh()
        ringtone?.stop()
        super.onDestroy()
    }

    private companion object {
        const val SERVICE = "kg.safetoo.mesh"
        const val PERMISSION_REQUEST = 7341
        const val MAX_BYTES = 8192
        const val ALARM_MS = 5000L
    }
}
