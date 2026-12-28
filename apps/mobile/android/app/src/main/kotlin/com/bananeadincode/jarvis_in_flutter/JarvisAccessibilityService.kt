package com.bananeadincode.jarvis_in_flutter

import android.accessibilityservice.AccessibilityService
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import java.text.Normalizer
import kotlinx.coroutines.CompletableDeferred

class JarvisAccessibilityService : AccessibilityService() {
    override fun onServiceConnected() {
        instance = this
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        val request = pending ?: return
        if (event.packageName?.toString() != WHATSAPP_PACKAGE) {
            return
        }
        val root = rootInActiveWindow ?: return
        val header = root.firstById("conversation_contact_name")?.text?.toString() ?: return
        request.lastHeader = header
        if (!sameName(header, request.contactName)) {
            return
        }
        val entry = root.firstById("entry")?.text?.toString() ?: return
        if (normalize(entry) != normalize(request.text)) {
            return
        }
        val send = root.firstById("send") ?: return
        if (send.performAction(AccessibilityNodeInfo.ACTION_CLICK)) {
            pending = null
            request.result.complete(WhatsAppResult.SENT)
        }
    }

    override fun onInterrupt() = Unit

    override fun onDestroy() {
        if (instance === this) {
            instance = null
        }
        pending?.result?.complete(WhatsAppResult.NO_SERVICE)
        pending = null
        super.onDestroy()
    }

    private fun AccessibilityNodeInfo.firstById(id: String): AccessibilityNodeInfo? =
        findAccessibilityNodeInfosByViewId("$WHATSAPP_PACKAGE:id/$id").firstOrNull()

    private class Request(val contactName: String, val text: String) {
        val result = CompletableDeferred<WhatsAppResult>()

        @Volatile
        var lastHeader: String? = null
    }

    companion object {
        private const val WHATSAPP_PACKAGE = "com.whatsapp"

        @Volatile
        var instance: JarvisAccessibilityService? = null
            private set

        @Volatile
        private var pending: Request? = null

        fun arm(contactName: String, text: String): CompletableDeferred<WhatsAppResult> {
            pending?.result?.complete(WhatsAppResult.TIMEOUT)
            return Request(contactName, text).also { pending = it }.result
        }

        fun disarm(): WhatsAppResult {
            val request = pending
            pending = null
            val header = request?.lastHeader
            val result = if (header != null && !sameName(header, request.contactName)) {
                WhatsAppResult.WRONG_CHAT
            } else {
                WhatsAppResult.TIMEOUT
            }
            request?.result?.complete(result)
            return result
        }

        private fun sameName(shown: String, expected: String): Boolean {
            val a = normalize(shown)
            val b = normalize(expected)
            return a.isNotEmpty() && (a == b || a.contains(b) || b.contains(a))
        }

        private fun normalize(text: String): String =
            Normalizer.normalize(text, Normalizer.Form.NFD)
                .replace(Regex("\\p{Mn}+"), "")
                .lowercase()
                .replace(Regex("\\s+"), " ")
                .trim()
    }
}
