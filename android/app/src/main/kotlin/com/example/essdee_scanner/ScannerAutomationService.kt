package com.example.essdee_scanner

import android.accessibilityservice.AccessibilityService
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

class ScannerAutomationService : AccessibilityService() {

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        try {
            // println("ScannerAutomation: onAccessibilityEvent: received event type: ${event?.eventType}")

            // Only trigger on window state changes (new screen/popup)
            if (event?.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED ||
                event?.eventType == AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED) {

                val rootNode = rootInActiveWindow
                if (rootNode == null) {
                    // println("ScannerAutomation: Root node is null, returning.")
                    return
                }
                // println("ScannerAutomation: Got root node: $rootNode")


                // 1. Find the button.
                val nodes = rootNode.findAccessibilityNodeInfosByText("Next")
                // println("ScannerAutomation: Found ${nodes.size} nodes with text 'Next'.")

                // 2. Click it instantly
                for (node in nodes) {
                    // println("ScannerAutomation: Evaluating node: $node")
                    if (node.isClickable && node.isEnabled) {
                        println("ScannerAutomation: Node is clickable and enabled, performing click.")
                        node.performAction(AccessibilityNodeInfo.ACTION_CLICK)
                        return // Click once and exit
                    }
                }
            }
        } catch (e: Exception) {
            println("ScannerAutomation: Error in onAccessibilityEvent: ${e.message}")
            // Catching generic Exception prevents the service from crashing and being disabled by Android
        }
    }

    override fun onInterrupt() {
        println("ScannerAutomation: onInterrupt: Service has been interrupted.")
    }
}
