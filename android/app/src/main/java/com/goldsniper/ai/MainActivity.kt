package com.goldsniper.ai

import android.app.Activity
import android.os.Bundle
import android.graphics.Color
import android.view.Gravity
import android.view.ViewGroup
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

class MainActivity : Activity() {
    private val executor = Executors.newSingleThreadExecutor()
    private lateinit var address: EditText
    private lateinit var token: EditText
    private lateinit var status: TextView
    private lateinit var details: TextView
    private val prefs by lazy { getSharedPreferences("goldsniper", MODE_PRIVATE) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.statusBarColor = Color.rgb(16, 24, 39)
        window.navigationBarColor = Color.rgb(16, 24, 39)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(22, 26, 22, 22)
            setBackgroundColor(Color.rgb(16, 24, 39))
        }
        val scroll = ScrollView(this)
        val content = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        scroll.addView(content)
        root.addView(scroll, ViewGroup.LayoutParams(-1, -1))

        content.addView(label("GoldSniper AI", 28, Color.WHITE))
        content.addView(label("Multi-broker MetaTrader 5 remote control", 14, 0xFFB7C5D8.toInt()))
        content.addView(label("Bridge address (private HTTPS address)", 14, Color.WHITE))
        address = EditText(this).apply {
            hint = "https://your-device.tailnet.ts.net"
            setSingleLine(true)
            setText(prefs.getString("address", ""))
            setTextColor(Color.WHITE); setHintTextColor(0xFF9AAAC0.toInt())
            setBackgroundColor(0xFF26364D.toInt())
        }
        content.addView(address, params())
        content.addView(label("Access token", 14, Color.WHITE))
        token = EditText(this).apply {
            hint = "Paste token printed by the Windows bridge"
            setSingleLine(true)
            setText(prefs.getString("token", ""))
            setTextColor(Color.WHITE); setHintTextColor(0xFF9AAAC0.toInt())
            setBackgroundColor(0xFF26364D.toInt())
        }
        content.addView(token, params())
        status = label("Not connected", 22, 0xFFFFD27A.toInt())
        content.addView(status)
        details = label("Enter the private bridge address and access token, then tap REFRESH STATUS.", 14, 0xFFB7C5D8.toInt())
        content.addView(details)

        content.addView(actionButton("SAVE CONNECTION & REFRESH", 0xFF425875.toInt()) { refreshStatus() })
        content.addView(actionButton("START EA", 0xFF16845B.toInt()) { sendCommand("enable") })
        content.addView(actionButton("STOP NEW TRADES", 0xFFB43B48.toInt()) { sendCommand("disable") })
        content.addView(actionButton("REFRESH STATUS", 0xFF425875.toInt()) { refreshStatus() })

        content.addView(label(
            "Safety: STOP NEW TRADES blocks new entries; it does not close an open position. " +
            "Keep the laptop, MT5, bridge and private Tailscale connection running. Never share your access token.",
            13, 0xFFFFD27A.toInt()
        ))
        setContentView(root)
    }

    private fun label(text: String, size: Int, color: Int) = TextView(this).apply {
        this.text = text
        textSize = size.toFloat()
        setTextColor(color)
        setPadding(0, 10, 0, 10)
    }

    private fun params() = LinearLayout.LayoutParams(-1, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
        bottomMargin = 12
    }

    private fun actionButton(text: String, color: Int, action: () -> Unit) = Button(this).apply {
        this.text = text
        setTextColor(Color.WHITE)
        setBackgroundColor(color)
        gravity = Gravity.CENTER
        setOnClickListener { action() }
        layoutParams = params()
    }

    private fun connection(): Pair<String, String>? {
        val base = address.text.toString().trim().trimEnd('/')
        val secret = token.text.toString().trim()
        if (!base.startsWith("https://") || secret.isBlank()) {
            status.text = "Connection details needed"
            details.text = "Use the private HTTPS address from Tailscale Serve and the token from the Windows bridge."
            return null
        }
        prefs.edit().putString("address", base).putString("token", secret).apply()
        return Pair(base, secret)
    }

    private fun request(path: String, method: String): JSONObject {
        val base = prefs.getString("address", "")?.trim()?.trimEnd('/') ?: ""
        val secret = prefs.getString("token", "")?.trim() ?: ""
        if (!base.startsWith("https://") || secret.isBlank()) throw IllegalArgumentException("Enter bridge address and access token.")
        val conn = (URL(base + path).openConnection() as HttpURLConnection).apply {
            requestMethod = method
            connectTimeout = 10000
            readTimeout = 10000
            setRequestProperty("Authorization", "Bearer $secret")
            setRequestProperty("Accept", "application/json")
        }
        try {
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val body = stream?.bufferedReader()?.use { it.readText() } ?: "{}"
            val json = JSONObject(body)
            if (code !in 200..299) throw IllegalStateException(json.optString("error", "HTTP $code"))
            return json
        } finally {
            conn.disconnect()
        }
    }

    private fun refreshStatus() {
        if (connection() == null) return
        status.text = "Connecting…"
        executor.execute {
            try {
                val result = request("/api/status", "GET")
                val mt5 = result.optJSONObject("mt5")
                runOnUiThread {
                    status.text = if (mt5 == null) "Bridge connected · waiting for EA" else "EA status received"
                    details.text = if (mt5 == null) result.optString("message") else
                        "Broker: ${mt5.optString("broker", "Unknown")}\n" +
                        "MT5 server: ${mt5.optString("server", "Unknown")}\n" +
                        "EA loaded: ${mt5.optBoolean("ea_loaded")}\n" +
                        "New trades: ${if (mt5.optBoolean("trading_enabled")) "ENABLED" else "STOPPED"}\n" +
                        "Symbol: ${mt5.optString("symbol")}\n" +
                        "Timeframe: ${mt5.optString("timeframe")}\n" +
                        "Risk: ${mt5.optDouble("risk_percent")} %\n" +
                        "MT5 server time: ${mt5.optString("server_time")}"
                }
            } catch (e: Exception) {
                runOnUiThread { status.text = "Connection failed"; details.text = e.message ?: "Unknown error" }
            }
        }
    }

    private fun sendCommand(command: String) {
        if (connection() == null) return
        status.text = "Sending command…"
        executor.execute {
            try {
                val result = request("/api/$command", "POST")
                runOnUiThread {
                    status.text = result.optString("message", "Command sent")
                    details.text = "Refreshing EA status…"
                }
                Thread.sleep(500)
                val current = request("/api/status", "GET")
                val mt5 = current.optJSONObject("mt5")
                runOnUiThread {
                    if (mt5 != null) details.text =
                        "Broker: ${mt5.optString("broker", "Unknown")}\n" +
                        "MT5 server: ${mt5.optString("server", "Unknown")}\n" +
                        "EA loaded: ${mt5.optBoolean("ea_loaded")}\n" +
                        "New trades: ${if (mt5.optBoolean("trading_enabled")) "ENABLED" else "STOPPED"}\n" +
                        "Symbol: ${mt5.optString("symbol")} · ${mt5.optString("timeframe")}"
                }
            } catch (e: Exception) {
                runOnUiThread { status.text = "Command failed"; details.text = e.message ?: "Unknown error" }
            }
        }
    }

    override fun onDestroy() {
        executor.shutdownNow()
        super.onDestroy()
    }
}
