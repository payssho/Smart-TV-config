package fr.veilleuse.lanceur

import android.content.Context
import android.content.Intent

/** Applis lançables, partagées par l'écran d'accueil et la télécommande. */
object Applis {

    /** Celles prévues pour la TV d'abord, puis les autres ; sans aucun lanceur. */
    fun lister(context: Context): List<Map<String, Any>> {
        val pm = context.packageManager
        // Les autres écrans d'accueil (le lanceur HTC d'origine) ne sont pas
        // des applis : les ouvrir ramènerait l'ancien accueil.
        val accueils = pm.queryIntentActivities(
            Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), 0,
        ).map { it.activityInfo.packageName }.toSet()
        val vus = LinkedHashMap<String, Map<String, Any>>()
        for ((categorie, tv) in listOf(
            Intent.CATEGORY_LEANBACK_LAUNCHER to true,
            Intent.CATEGORY_LAUNCHER to false,
        )) {
            val intention = Intent(Intent.ACTION_MAIN).addCategory(categorie)
            for (info in pm.queryIntentActivities(intention, 0)) {
                val paquet = info.activityInfo.packageName
                if (paquet == context.packageName || paquet in accueils || vus.containsKey(paquet)) continue
                vus[paquet] = mapOf(
                    "paquet" to paquet,
                    "nom" to info.loadLabel(pm).toString(),
                    "tv" to tv,
                )
            }
        }
        return vus.values.toList()
    }

    fun lancer(context: Context, paquet: String): Boolean {
        val pm = context.packageManager
        val intention = pm.getLeanbackLaunchIntentForPackage(paquet)
            ?: pm.getLaunchIntentForPackage(paquet)
            ?: return false
        return demarrer(context, intention)
    }

    fun demarrer(context: Context, intention: Intent): Boolean = try {
        context.startActivity(intention.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: Exception) {
        // ActivityNotFoundException ou SecurityException (activité non exportée).
        false
    }
}
