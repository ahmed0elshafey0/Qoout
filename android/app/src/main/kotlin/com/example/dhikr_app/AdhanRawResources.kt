package com.example.dhikr_app

internal object AdhanRawResources {
    const val DEFAULT_VOICE = "quds_nagy_qazaz"
    const val SYSTEM_NOTIFICATION = "system_notification"

    val voices = setOf(
        "quds_nour_al_din_hamza",
        "nasr_el_din_tobar",
        "makkah_ali_ahmed_molla",
        "quds_nagy_qazaz",
        "cairo_ahmed_hadad",
        "cairo_abdelbaset_abd_elsamad",
        "cairo_mohamed_refaat",
        "madinah_essam_bukhari",
        "cairo_mahmoud_kalil_elhosary",
        "cairo_mohamed_ali_elbana",
        "mahmoud_mohamed_ramadan",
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

}
