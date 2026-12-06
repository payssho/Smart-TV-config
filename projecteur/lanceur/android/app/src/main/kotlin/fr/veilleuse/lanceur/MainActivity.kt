package fr.veilleuse.lanceur

import android.app.ActivityManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.lang.ref.WeakReference
import java.net.Inet4Address
import java.net.NetworkInterface

/**
 * Écran d'accueil « Veilleuse » du projecteur (ADR 0025).
 *
 * Tout le dessin est en Flutter ; ce côté Android ne fait que ce que Dart ne
 * peut pas faire seul : lister les applis lançables, lancer une appli, ouvrir
 * un écran de réglages (y compris ceux du fabricant : trapèze, mise au point)
 * et lire la mémoire. Aucune permission particulière, aucun root.
 */
class MainActivity : FlutterActivity() {

    override fun onResume() {
        super.onResume()
        actuelle = WeakReference(this)
    }

    override fun onPause() {
        if (actuelle?.get() === this) actuelle = null
        super.onPause()
    }

    companion object {
        private var actuelle: WeakReference<MainActivity>? = null

        /**
         * L'écran d'accueil quand il est au premier plan : la télécommande du
         * téléphone lui remet alors de vraies touches de croix (ADR 0029).
         * Lu et écrit sur le fil principal seulement.
         */
        val devant: MainActivity? get() = actuelle?.get()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "veilleuse/systeme")
            .setMethodCallHandler { appel, reponse ->
                when (appel.method) {
                    "applis" -> reponse.success(applis())
                    "icone" -> reponse.success(icone(appel.argument<String>("paquet")!!))
                    "lancer" -> reponse.success(lancer(appel.argument<String>("paquet")!!))
                    "ouvrir" -> reponse.success(
                        ouvrir(
                            appel.argument<String>("action"),
                            appel.argument<String>("composant"),
                            appel.argument<String>("lien"),
                        )
                    )
                    "memoire" -> reponse.success(memoire())
                    "telephone" -> reponse.success(telephone())
                    "lirePref" -> reponse.success(prefs().getString(appel.argument<String>("cle"), null))
                    "ecrirePref" -> {
                        prefs().edit()
                            .putString(appel.argument<String>("cle"), appel.argument<String>("valeur"))
                            .apply()
                        reponse.success(null)
                    }
                    else -> reponse.notImplemented()
                }
            }
    }

    private fun prefs() = getSharedPreferences("veilleuse", Context.MODE_PRIVATE)

    private fun applis(): List<Map<String, Any>> = Applis.lister(this)

    /**
     * Icône de l'appli en PNG. Plus de bannière TV : elles arrivent chacune
     * dans une case de sa couleur, ce qui faisait des pavés disparates sur le
     * fond (2026-12-03) ; les services en avant ont leur marque vectorielle.
     */
    private fun icone(paquet: String): ByteArray? = try {
        enPng(packageManager.getApplicationIcon(paquet))
    } catch (e: PackageManager.NameNotFoundException) {
        null
    }

    private fun enPng(image: Drawable): ByteArray {
        val bitmap = if (image is BitmapDrawable && image.bitmap != null) {
            reduire(image.bitmap)
        } else {
            // Icônes adaptatives ou vectorielles : dessinées à 192 px au plus,
            // assez pour une tuile en 720p, sans gâcher de mémoire.
            val l = image.intrinsicWidth.coerceIn(1, 192)
            val h = image.intrinsicHeight.coerceIn(1, 192)
            Bitmap.createBitmap(l, h, Bitmap.Config.ARGB_8888).also {
                val toile = Canvas(it)
                image.setBounds(0, 0, l, h)
                image.draw(toile)
            }
        }
        return ByteArrayOutputStream().use {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
            it.toByteArray()
        }
    }

    /**
     * Icônes à 192 px au plus : certaines applis livrent des
     * images de 512 px ou plus, inutiles pour une tuile de 720p et coûteuses en
     * mémoire (PSS mesuré à 94 Mo le 2026-12-03, cible 90 Mo).
     */
    private fun reduire(b: Bitmap): Bitmap {
        val echelle = minOf(192f / b.width, 192f / b.height, 1f)
        if (echelle >= 1f) return b
        return Bitmap.createScaledBitmap(
            b,
            (b.width * echelle).toInt().coerceAtLeast(1),
            (b.height * echelle).toInt().coerceAtLeast(1),
            true,
        )
    }

    /**
     * État de la télécommande du téléphone (ADR 0027) : service activé ou non,
     * et adresse IPv4 locale du projecteur (Wi-Fi ou Ethernet), sans
     * permission particulière.
     */
    private fun telephone(): Map<String, Any?> {
        val services = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
        ) ?: ""
        val actif = services.split(':').any {
            it.startsWith("$packageName/") && it.endsWith("TelecommandeService")
        }
        val adresse = try {
            NetworkInterface.getNetworkInterfaces()?.toList().orEmpty()
                .filter { it.isUp && !it.isLoopback }
                .flatMap { it.inetAddresses.toList() }
                .firstOrNull { it is Inet4Address && it.isSiteLocalAddress }
                ?.hostAddress
        } catch (e: Exception) {
            null
        }
        return mapOf("actif" to actif, "adresse" to adresse)
    }

    private fun lancer(paquet: String): Boolean = Applis.lancer(this, paquet)

    /**
     * Ouvre un écran de réglages, par action (« android.settings.WIFI_SETTINGS »)
     * par composant explicite (« paquet/.Activite ») pour les réglages du
     * fabricant, ou par lien (fiche Play Store « market://details?id=… »).
     * Renvoie false si rien ne répond : Dart essaie alors la suite.
     */
    private fun ouvrir(action: String?, composant: String?, lien: String?): Boolean {
        val intention = when {
            lien != null -> Intent(Intent.ACTION_VIEW, Uri.parse(lien))
            composant != null -> {
                val nom = ComponentName.unflattenFromString(composant) ?: return false
                Intent().setComponent(nom)
            }
            action != null -> Intent(action)
            else -> return false
        }
        return demarrer(intention)
    }

    private fun demarrer(intention: Intent): Boolean = Applis.demarrer(this, intention)

    private fun memoire(): Map<String, Long> {
        val info = ActivityManager.MemoryInfo()
        (getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager).getMemoryInfo(info)
        return mapOf("disponible" to info.availMem, "totale" to info.totalMem)
    }
}
