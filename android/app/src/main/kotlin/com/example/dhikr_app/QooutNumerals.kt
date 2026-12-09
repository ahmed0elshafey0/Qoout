package com.example.dhikr_app

import android.content.Context
import android.content.SharedPreferences

internal object QooutNumerals {
    fun useIndic(prefs: SharedPreferences): Boolean =
        prefs.getBoolean("flutter.qoout_indic_numerals", false)

    fun useIndic(context: Context): Boolean =
        useIndic(context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE))

    fun format(text: String, indic: Boolean): String = buildString(text.length) {
        val zero = if (indic) '٠' else '0'
        for (char in text) {
            val value = when (char) {
                in '0'..'9' -> char - '0'
                in '٠'..'٩' -> char - '٠'
                in '۰'..'۹' -> char - '۰'
                else -> null
            }
            append(if (value == null) char else zero + value)
        }
    }
}
