package com.bananeadincode.jarvis_in_flutter

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.ContactsContract.CommonDataKinds.Phone
import android.provider.Settings
import android.telecom.TelecomManager
import android.telephony.PhoneNumberUtils
import android.telephony.SmsManager
import android.telephony.TelephonyManager
import java.util.Locale
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull

class CommsController(
    private val context: Context,
    private val activity: Activity,
) : CommsHostApi {
    private val telecom = context.getSystemService(TelecomManager::class.java)

    override fun permissions(): CommsPermissions = CommsPermissions(
        contacts = granted(Manifest.permission.READ_CONTACTS),
        calls = granted(Manifest.permission.CALL_PHONE),
        answerCalls = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            granted(Manifest.permission.ANSWER_PHONE_CALLS),
        sms = granted(Manifest.permission.SEND_SMS),
        location = granted(Manifest.permission.ACCESS_FINE_LOCATION) ||
            granted(Manifest.permission.ACCESS_COARSE_LOCATION),
        whatsAppService = JarvisAccessibilityService.instance != null,
    )

    override fun requestPermissions() {
        val wanted = buildList {
            add(Manifest.permission.READ_CONTACTS)
            add(Manifest.permission.CALL_PHONE)
            add(Manifest.permission.SEND_SMS)
            add(Manifest.permission.ACCESS_FINE_LOCATION)
            add(Manifest.permission.ACCESS_COARSE_LOCATION)
            add(Manifest.permission.READ_CALENDAR)
            add(Manifest.permission.WRITE_CALENDAR)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                add(Manifest.permission.ANSWER_PHONE_CALLS)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                add(Manifest.permission.POST_NOTIFICATIONS)
            }
        }
        activity.requestPermissions(wanted.toTypedArray(), REQUEST_CODE)
    }

    override fun openAccessibilitySettings() {
        context.startActivity(
            Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    override fun contacts(): List<ContactPhone> {
        require(Manifest.permission.READ_CONTACTS)
        val projection = arrayOf(
            Phone.DISPLAY_NAME,
            Phone.NUMBER,
            Phone.NORMALIZED_NUMBER,
            Phone.TYPE,
            Phone.LABEL,
        )
        val country = countryIso()
        val found = mutableListOf<ContactPhone>()
        context.contentResolver.query(
            Phone.CONTENT_URI,
            projection,
            null,
            null,
            "${Phone.DISPLAY_NAME} ASC",
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                val name = cursor.getString(0) ?: continue
                val raw = cursor.getString(1) ?: continue
                val number = cursor.getString(2)
                    ?: PhoneNumberUtils.formatNumberToE164(raw, country)
                    ?: raw
                val type = cursor.getInt(3)
                found += ContactPhone(
                    name = name,
                    number = number,
                    mobile = type == Phone.TYPE_MOBILE,
                    label = Phone.getTypeLabel(context.resources, type, cursor.getString(4))
                        ?.toString(),
                )
            }
        }
        return found.distinctBy { it.name to it.number.filter(Char::isDigit) }
    }

    override fun call(number: String): Boolean {
        require(Manifest.permission.CALL_PHONE)
        telecom.placeCall(Uri.fromParts("tel", number, null), Bundle())
        return true
    }

    override fun sendSms(number: String, text: String) {
        require(Manifest.permission.SEND_SMS)
        val manager = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(SmsManager::class.java)
        } else {
            @Suppress("DEPRECATION")
            SmsManager.getDefault()
        }
        manager.sendMultipartTextMessage(number, null, manager.divideMessage(text), null, null)
    }

    override fun answerCall(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return false
        }
        require(Manifest.permission.ANSWER_PHONE_CALLS)
        telecom.acceptRingingCall()
        return true
    }

    override fun endCall(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
            return false
        }
        require(Manifest.permission.ANSWER_PHONE_CALLS)
        @Suppress("DEPRECATION")
        return telecom.endCall()
    }

    override suspend fun location(): DeviceLocation? {
        if (!permissions().location) {
            throw CommsFlutterError("no_permission", "Jarvis no tiene permiso de ubicación.")
        }
        val manager = context.getSystemService(LocationManager::class.java)
        val provider = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)
            .firstOrNull { manager.isProviderEnabled(it) }
            ?: return null
        val fresh = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            withTimeoutOrNull(LOCATION_TIMEOUT_MS) { currentLocation(manager, provider) }
        } else {
            null
        }
        val location = fresh ?: lastKnownLocation(manager) ?: return null
        return DeviceLocation(
            latitude = location.latitude,
            longitude = location.longitude,
            accuracy = location.accuracy.toDouble(),
            time = location.time,
        )
    }

    override suspend fun sendWhatsApp(
        number: String,
        text: String,
        contactName: String,
    ): WhatsAppResult {
        if (!isInstalled(WHATSAPP_PACKAGE)) {
            return WhatsAppResult.NOT_INSTALLED
        }
        if (JarvisAccessibilityService.instance == null) {
            return WhatsAppResult.NO_SERVICE
        }
        val pending = JarvisAccessibilityService.arm(contactName, text)
        val digits = number.filter(Char::isDigit)
        val chat = Intent(
            Intent.ACTION_VIEW,
            Uri.parse("https://api.whatsapp.com/send?phone=$digits&text=${Uri.encode(text)}"),
        ).setPackage(WHATSAPP_PACKAGE).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(chat)
        return withTimeoutOrNull(WHATSAPP_TIMEOUT_MS) { pending.await() }
            ?: JarvisAccessibilityService.disarm()
    }

    @Suppress("MissingPermission")
    private suspend fun currentLocation(manager: LocationManager, provider: String): Location? =
        suspendCancellableCoroutine { continuation ->
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                manager.getCurrentLocation(provider, null, context.mainExecutor) {
                    continuation.resume(it)
                }
            } else {
                continuation.resume(null)
            }
        }

    @Suppress("MissingPermission")
    private fun lastKnownLocation(manager: LocationManager): Location? =
        manager.getProviders(true)
            .mapNotNull { manager.getLastKnownLocation(it) }
            .maxByOrNull { it.time }

    private fun countryIso(): String {
        val telephony = context.getSystemService(TelephonyManager::class.java)
        val iso = telephony?.networkCountryIso?.takeIf { it.isNotBlank() }
            ?: telephony?.simCountryIso?.takeIf { it.isNotBlank() }
            ?: Locale.getDefault().country
        return iso.uppercase(Locale.ROOT)
    }

    private fun isInstalled(packageName: String): Boolean = try {
        context.packageManager.getPackageInfo(packageName, 0)
        true
    } catch (error: PackageManager.NameNotFoundException) {
        false
    }

    private fun granted(permission: String): Boolean =
        context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun require(permission: String) {
        if (!granted(permission)) {
            throw CommsFlutterError("no_permission", "Falta el permiso $permission.")
        }
    }

    companion object {
        private const val WHATSAPP_PACKAGE = "com.whatsapp"
        private const val REQUEST_CODE = 31
        private const val LOCATION_TIMEOUT_MS = 10_000L
        private const val WHATSAPP_TIMEOUT_MS = 12_000L
    }
}
