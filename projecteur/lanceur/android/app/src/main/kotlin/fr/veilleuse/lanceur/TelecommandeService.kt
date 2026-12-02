package fr.veilleuse.lanceur

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.Context
import android.graphics.Path
import android.media.AudioManager
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.KeyEvent
import android.view.View
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * Télécommande du téléphone (ADR 0027).
 *
 * Un service d'accessibilité, activé une fois par adb
 * (`adb/activer-telecommande.sh`), sans root : c'est la seule voie sur
 * Android 11 pour toucher l'écran à la place de l'utilisateur (mode souris,
 * défilement dans Netflix), revenir en arrière ou à l'accueil depuis
 * n'importe quelle appli. Il ouvre le serveur du téléphone et s'annonce sur
 * le réseau (`_veilleuse._tcp`). Android le garde en vie même quand une
 * appli vidéo prend toute la mémoire.
 *
 * Il n'écoute aucun événement : il ne lit l'écran que pour déplacer le focus
 * quand le téléphone le demande.
 */
class TelecommandeService : AccessibilityService() {

    private val principal = Handler(Looper.getMainLooper())
    private lateinit var curseur: Curseur
    private var serveur: Serveur? = null
    private var annonce: NsdManager.RegistrationListener? = null

    override fun onServiceConnected() {
        curseur = Curseur(this)
        val prefs = getSharedPreferences("veilleuse", Context.MODE_PRIVATE)
        serveur = Serveur(
            port = Serveur.PORT,
            appairage = Appairage(prefs),
            nomAppareil = nomAppareil(),
            afficherCode = { code -> principal.post { curseur.afficherCode(code) } },
            executer = ::executer,
        ).also {
            try {
                it.demarrer()
                annoncer()
            } catch (e: Exception) {
                Log.e(TAG, "serveur impossible : $e")
            }
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}

    override fun onInterrupt() {}

    override fun onDestroy() {
        serveur?.arreter()
        annonce?.let { runCatching { getSystemService(NsdManager::class.java).unregisterService(it) } }
        if (::curseur.isInitialized) principal.post { curseur.fermer() }
        super.onDestroy()
    }

    private fun nomAppareil(): String = "Projecteur ${Build.MODEL}"

    private fun annoncer() {
        val info = NsdServiceInfo().apply {
            serviceName = "Veilleuse"
            serviceType = "_veilleuse._tcp"
            port = Serveur.PORT
        }
        val ecouteur = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(i: NsdServiceInfo) {
                Log.i(TAG, "annoncé : ${i.serviceName}")
            }

            override fun onRegistrationFailed(i: NsdServiceInfo, code: Int) {
                Log.w(TAG, "annonce refusée $code")
            }

            override fun onServiceUnregistered(i: NsdServiceInfo) {}
            override fun onUnregistrationFailed(i: NsdServiceInfo, code: Int) {}
        }
        getSystemService(NsdManager::class.java)
            .registerService(info, NsdManager.PROTOCOL_DNS_SD, ecouteur)
        annonce = ecouteur
    }

    /** Appelé sur le fil du téléphone ; l'écran se touche sur le fil principal. */
    private fun executer(c: JSONObject): JSONObject? = when (c.optString("t")) {
        "ping" -> JSONObject().put("t", "pong")
        "souris" -> {
            val dx = c.optDouble("dx", 0.0).toFloat()
            val dy = c.optDouble("dy", 0.0).toFloat()
            principal.post { curseur.deplacer(dx, dy) }
            null
        }
        "clic" -> {
            surPrincipal { if (curseur.visible) toucher(curseur.x, curseur.y) }
            null
        }
        "defiler" -> {
            surPrincipal { defiler(c.optString("sens"), c.optDouble("force", 1.0).toFloat()) }
            null
        }
        "touche" -> {
            surPrincipal { touche(c.optString("nom")) }
            null
        }
        "texte" -> JSONObject().put("t", "texte").put("ok", surPrincipal { ecrire(c.optString("valeur")) })
        "lancer" -> JSONObject().put("t", "lancer").put("ok", Applis.lancer(this, c.optString("paquet")))
        "applis" -> JSONObject().put("t", "applis").put(
            "liste",
            JSONArray(Applis.lister(this).map { JSONObject(it) }),
        )
        "lampes" -> {
            // Même clé que le lanceur (lumieres/maison.dart) : il la relit
            // à son retour au premier plan.
            val liste = c.optJSONArray("liste") ?: JSONArray()
            getSharedPreferences("veilleuse", Context.MODE_PRIVATE).edit()
                .putString("lampes.v1", liste.toString()).apply()
            JSONObject().put("t", "lampes").put("ok", true)
        }
        else -> JSONObject().put("t", "inconnu").put("commande", c.optString("t"))
    }

    /** Exécute [action] sur le fil principal et attend son résultat (1 s au plus). */
    private fun <T> surPrincipal(action: () -> T): T? {
        var resultat: T? = null
        val fini = CountDownLatch(1)
        principal.post {
            try {
                resultat = action()
            } finally {
                fini.countDown()
            }
        }
        fini.await(1, TimeUnit.SECONDS)
        return resultat
    }

    private fun toucher(x: Float, y: Float) {
        val trace = Path().apply { moveTo(x, y) }
        geste(trace, 60)
    }

    /**
     * Défilement : un glissement du doigt au pointeur (ou au centre). « bas »
     * montre ce qui est plus bas, donc le doigt monte.
     */
    private fun defiler(sens: String, force: Float) {
        val (l, h) = curseur.ecran()
        val x = if (curseur.visible) curseur.x else l / 2f
        val y = if (curseur.visible) curseur.y else h / 2f
        val dist = (if (sens == "haut" || sens == "bas") h else l) * 0.3f * force.coerceIn(0.2f, 2f)
        val (dx, dy) = when (sens) {
            "bas" -> 0f to -dist
            "haut" -> 0f to dist
            "droite" -> -dist to 0f
            "gauche" -> dist to 0f
            else -> return
        }
        // Départ décalé pour que tout le glissement tienne dans l'écran.
        val x0 = caler(x, dx, l)
        val y0 = caler(y, dy, h)
        val trace = Path().apply {
            moveTo(x0, y0)
            lineTo(x0 + dx, y0 + dy)
        }
        geste(trace, 280)
    }

    private fun caler(depart: Float, delta: Float, taille: Int): Float {
        val bas = 1f + maxOf(0f, -delta)
        val haut = taille - 1f - maxOf(0f, delta)
        return if (bas <= haut) depart.coerceIn(bas, haut) else taille / 2f
    }

    private fun geste(trace: Path, duree: Long) {
        val geste = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(trace, 0, duree))
            .build()
        dispatchGesture(geste, null, null)
    }

    private fun touche(nom: String) {
        when (nom) {
            "retour" -> performGlobalAction(GLOBAL_ACTION_BACK)
            "accueil" -> performGlobalAction(GLOBAL_ACTION_HOME)
            "recents" -> performGlobalAction(GLOBAL_ACTION_RECENTS)
            "haut" -> deplacerFocus(View.FOCUS_UP)
            "bas" -> deplacerFocus(View.FOCUS_DOWN)
            "gauche" -> deplacerFocus(View.FOCUS_LEFT)
            "droite" -> deplacerFocus(View.FOCUS_RIGHT)
            "ok" -> valider()
            "lecture" -> media(KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE)
            "suivant" -> media(KeyEvent.KEYCODE_MEDIA_NEXT)
            "precedent" -> media(KeyEvent.KEYCODE_MEDIA_PREVIOUS)
            "avance" -> media(KeyEvent.KEYCODE_MEDIA_FAST_FORWARD)
            "recul" -> media(KeyEvent.KEYCODE_MEDIA_REWIND)
            "volume+" -> volume(AudioManager.ADJUST_RAISE)
            "volume-" -> volume(AudioManager.ADJUST_LOWER)
            "muet" -> volume(AudioManager.ADJUST_TOGGLE_MUTE)
        }
    }

    /**
     * Croix sans injection de touches (impossible sans root sur Android 11) :
     * on cherche l'élément voisin de celui qui a le focus et on le lui donne.
     * Marche dans les applis faites pour la télécommande ; ailleurs, le mode
     * souris prend le relais.
     */
    private fun deplacerFocus(direction: Int) {
        val racine = rootInActiveWindow ?: return
        val actuel = racine.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
        if (actuel == null) {
            premierFocusable(racine)?.performAction(AccessibilityNodeInfo.ACTION_FOCUS)
            return
        }
        actuel.focusSearch(direction)?.performAction(AccessibilityNodeInfo.ACTION_FOCUS)
    }

    private fun premierFocusable(n: AccessibilityNodeInfo): AccessibilityNodeInfo? {
        if (n.isFocusable && n.isVisibleToUser) return n
        for (i in 0 until n.childCount) {
            val trouve = n.getChild(i)?.let(::premierFocusable)
            if (trouve != null) return trouve
        }
        return null
    }

    /** OK : clic sur l'élément qui a le focus, ou sur son premier parent cliquable. */
    private fun valider() {
        var n = rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
        while (n != null && !n.isClickable) n = n.parent
        n?.performAction(AccessibilityNodeInfo.ACTION_CLICK)
    }

    /** Remplit le champ de texte qui a le focus (recherche Netflix, YouTube…). */
    private fun ecrire(texte: String): Boolean {
        val champ = rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT) ?: return false
        if (!champ.isEditable) return false
        val args = Bundle().apply {
            putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, texte)
        }
        return champ.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)
    }

    private fun media(code: Int) {
        val audio = getSystemService(AudioManager::class.java)
        val t = SystemClock.uptimeMillis()
        audio.dispatchMediaKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_DOWN, code, 0))
        audio.dispatchMediaKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_UP, code, 0))
    }

    private fun volume(sens: Int) {
        getSystemService(AudioManager::class.java)
            .adjustStreamVolume(AudioManager.STREAM_MUSIC, sens, AudioManager.FLAG_SHOW_UI)
    }

    companion object {
        private const val TAG = "VeilleuseTelecommande"
    }
}
