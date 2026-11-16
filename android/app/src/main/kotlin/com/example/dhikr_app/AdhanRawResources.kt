package com.example.dhikr_app

/** Static resource references keep the selected MP3s packaged in release APKs. */
internal object AdhanRawResources {
    const val SYSTEM_NOTIFICATION = "system_notification"

    val voiceResourceIds: Map<String, Int> = mapOf(
        "quds_nour_al_din_hamza" to R.raw.quds_nour_al_din_hamza,
        "nasr_el_din_tobar" to R.raw.nasr_el_din_tobar,
        "makkah_ali_ahmed_molla" to R.raw.makkah_ali_ahmed_molla,
        "quds_nagy_qazaz" to R.raw.quds_nagy_qazaz,
        "cairo_ahmed_hadad" to R.raw.cairo_ahmed_hadad,
        "cairo_abdelbaset_abd_elsamad" to R.raw.cairo_abdelbaset_abd_elsamad,
        "cairo_mohamed_refaat" to R.raw.cairo_mohamed_refaat,
        "madinah_essam_bukhari" to R.raw.madinah_essam_bukhari,
        "cairo_mahmoud_kalil_elhosary" to R.raw.cairo_mahmoud_kalil_elhosary,
        "cairo_mohamed_ali_elbana" to R.raw.cairo_mohamed_ali_elbana,
    )

    fun normalize(name: String): String {
        val normalized = name.lowercase(java.util.Locale.ROOT)
            .replace(Regex("[^a-z0-9]+"), "_").trim('_')
        return when (normalized) {
            "abdelbaset_abdelsamad" -> "cairo_abdelbaset_abd_elsamad"
            "makkah_azan" -> "makkah_ali_ahmed_molla"
            "quds_azan", "egypt_azan", "cairo_fajr_azan" -> "quds_nagy_qazaz"
            else -> normalized
        }
    }

    fun resourceId(name: String): Int = voiceResourceIds[normalize(name)] ?: 0
}
