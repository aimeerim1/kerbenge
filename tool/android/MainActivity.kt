package kg.safetoo

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.Looper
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

/** Battery level, the dialer, SMS and SafeMesh (Nearby Connections). */
class MainActivity : FlutterActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private var events: EventChannel.EventSink? = null
    private var permissionResult: MethodChannel.Result? = null

    private var running = false
    private var myName = ""

    /** Endpoint id to the name that the other phone advertises. */
    private val found = HashMap<String, String>()
    private val connected = HashSet<String>()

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
            "meshPermissions" -> askMeshPermissions(result)
            "meshStart" -> startMesh(call.argument<String>("name") ?: "SafeToo", result)
            "meshStop" -> {
                stopMesh()
                result.success(null)
            }
            "meshSend" -> {
                val id = call.argument<String>("id") ?: ""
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

    private fun emit(event: String, id: String = "", text: String = "") {
        handler.post { events?.success(mapOf("event" to event, "id" to id, "text" to text)) }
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
        handler.removeCallbacksAndMessages(null)
        client.stopAdvertising()
        client.stopDiscovery()
        client.stopAllEndpoints()
        found.clear()
        connected.clear()
    }

    private val discoveryCallback = object : EndpointDiscoveryCallback() {
        override fun onEndpointFound(id: String, info: DiscoveredEndpointInfo) {
            found[id] = info.endpointName
            emit("found", id, info.endpointName)
            connect(id)
        }

        override fun onEndpointLost(id: String) {
            found.remove(id)
            emit("lost", id)
        }
    }

    /** Only one of the two phones asks, otherwise both requests can fail. */
    private fun connect(id: String) {
        val name = found[id] ?: return
        if (!running || id in connected || myName >= name) return
        client.requestConnection(myName, id, connectionCallback)
            .addOnFailureListener { handler.postDelayed({ connect(id) }, RETRY_MS) }
    }

    private val connectionCallback = object : ConnectionLifecycleCallback() {
        override fun onConnectionInitiated(id: String, info: ConnectionInfo) {
            found[id] = info.endpointName
            client.acceptConnection(id, payloadCallback)
        }

        override fun onConnectionResult(id: String, resolution: ConnectionResolution) {
            if (resolution.status.isSuccess) {
                connected.add(id)
                emit("connected", id, found[id] ?: "")
            } else {
                handler.postDelayed({ connect(id) }, RETRY_MS)
            }
        }

        override fun onDisconnected(id: String) {
            connected.remove(id)
            emit("disconnected", id)
            handler.postDelayed({ connect(id) }, RETRY_MS)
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
        super.onDestroy()
    }

    private companion object {
        const val SERVICE = "kg.safetoo.mesh"
        const val PERMISSION_REQUEST = 7341
        const val RETRY_MS = 4000L
        const val MAX_BYTES = 4096
    }
}
