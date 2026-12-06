package fr.veilleuse.lanceur

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.Context
import android.graphics.Path
import android.graphics.Rect
import android.media.AudioManager
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.InputDevice
import android.view.KeyCharacterMap
import android.view.KeyEvent
import android.view.View
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo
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
 * Il n'écoute aucun événement : il ne lit l'écran que quand le téléphone le
 * demande (focus, clic sous le pointeur, liste à faire défiler, champ de
 * texte). Choix détaillés dans les ADR 0027 et 0029.
 */
class TelecommandeService : AccessibilityService() {

    private val principal = Handler(Looper.getMainLooper())
    private lateinit var curseur: Curseur
    private var serveur: Serveur? = null
    private var annonce: NsdManager.RegistrationListener? = null
    private var gesteEnCours = false
    private var dernierDefilement = 0L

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
            surPrincipal { cliquer() }
            null
        }
        "defiler" -> {
            val sens = Direction.depuis(c.optString("sens"))
            if (sens != null) surPrincipal { defiler(sens, c.optDouble("force", 1.0).toFloat()) }
            null
        }
        "touche" -> {
            surPrincipal { touche(c.optString("nom")) }
            null
        }
        "texte" -> JSONObject().put("t", "texte").put("ok", surPrincipal { ecrire(c.optString("valeur")) } == true)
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

    /**
     * Exécute [action] sur le fil principal et attend son résultat (1 s au
     * plus). Une erreur est journalisée, jamais relancée : sur le fil
     * principal, elle tuerait le lanceur et la télécommande avec.
     */
    private fun <T> surPrincipal(action: () -> T): T? {
        var resultat: T? = null
        val fini = CountDownLatch(1)
        principal.post {
            try {
                resultat = action()
            } catch (e: Exception) {
                Log.w(TAG, "action impossible : $e")
            } finally {
                fini.countDown()
            }
        }
        fini.await(1, TimeUnit.SECONDS)
        return resultat
    }

    // ---- Pavé tactile -------------------------------------------------------

    /**
     * Clic du pavé. Avant le 6/12, il ne faisait rien dès que le pointeur
     * s'était caché (6 s sans bouger) ou n'avait jamais été montré : c'était
     * presque toujours le cas quand on touchait le pavé.
     *
     * Le pointeur réapparaît là où il était. On clique d'abord l'élément sous
     * le pointeur par l'arbre d'accessibilité (sûr, même là où les touchers
     * simulés sont ignorés), sinon on touche l'écran. Pointeur jamais placé :
     * le clic valide l'élément qui a le focus, comme OK, et montre le
     * pointeur au centre.
     */
    private fun cliquer() {
        if (!curseur.place) {
            if (!valider()) Log.i(TAG, "clic : pointeur jamais placé, rien n'a le focus")
            curseur.reveler()
            return
        }
        curseur.reveler()
        val x = curseur.x
        val y = curseur.y
        val noeud = noeudSous(x, y) { it.isClickable && it.isEnabled }
        if (noeud != null && noeud.performAction(AccessibilityNodeInfo.ACTION_CLICK)) return
        toucher(x, y)
    }

    private fun toucher(x: Float, y: Float) {
        val trace = Path().apply { moveTo(x, y) }
        geste(trace, 60)
    }

    /**
     * Défilement. Avant le 6/12, seul un glissement simulé de 280 ms était
     * envoyé, et chaque nouveau glissement annulait le précédent : un geste à
     * deux doigts en enchaînait plusieurs, qui s'annulaient tous sauf le
     * dernier, et les listes faites pour la télécommande ignorent souvent ces
     * glissements.
     *
     * Maintenant : on demande à la liste sous le pointeur (ou au centre) de
     * défiler, par l'arbre d'accessibilité ; c'est ce que comprennent Netflix,
     * YouTube, les listes Android et Flutter. À défaut seulement, on glisse
     * le doigt, sans jamais couper un glissement en cours.
     */
    private fun defiler(sens: Direction, force: Float) {
        val maintenant = SystemClock.uptimeMillis()
        if (maintenant - dernierDefilement < ECART_DEFILEMENT_MS) return
        val (l, h) = curseur.ecran()
        val x = if (curseur.visible) curseur.x else l / 2f
        val y = if (curseur.visible) curseur.y else h / 2f
        val action = listeQuiDefile(x, y, sens)
        if (action != null && action.first.performAction(action.second.id)) {
            dernierDefilement = maintenant
            return
        }
        if (gesteEnCours) return
        dernierDefilement = maintenant
        val p = Navigation.glissement(sens, x, y, l, h, force)
        val trace = Path().apply {
            moveTo(p[0], p[1])
            lineTo(p[2], p[3])
        }
        geste(trace, 280)
    }

    /** La liste à faire défiler : celle sous ([x], [y]), sinon la plus grande. */
    private fun listeQuiDefile(
        x: Float,
        y: Float,
        sens: Direction,
    ): Pair<AccessibilityNodeInfo, AccessibilityNodeInfo.AccessibilityAction>? {
        fun action(n: AccessibilityNodeInfo) = actionDefilement(n, sens)
        noeudSous(x, y) { it.isVisibleToUser && action(it) != null }?.let { return it to action(it)!! }
        val racine = racineActive() ?: return null
        var meilleur: AccessibilityNodeInfo? = null
        var aire = 0L
        parcourir(racine) { n ->
            if (n.isVisibleToUser && action(n) != null) {
                val a = boite(n).aire
                if (a > aire) {
                    aire = a
                    meilleur = n
                }
            }
        }
        return meilleur?.let { it to action(it)!! }
    }

    private fun actionDefilement(
        n: AccessibilityNodeInfo,
        sens: Direction,
    ): AccessibilityNodeInfo.AccessibilityAction? {
        val annoncees = ACTIONS_DEFILEMENT.filterValues { a -> n.actionList.any { it.id == a.id } }.keys
        if (annoncees.isEmpty()) return null
        val grille = n.collectionInfo
        val horizontal = Navigation.horizontal(grille?.rowCount, grille?.columnCount, n.className?.toString())
        return Navigation.actionDefilement(sens, annoncees, horizontal)?.let { ACTIONS_DEFILEMENT[it] }
    }

    private fun geste(trace: Path, duree: Long) {
        val geste = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(trace, 0, duree))
            .build()
        val fin = object : GestureResultCallback() {
            override fun onCompleted(g: GestureDescription?) {
                gesteEnCours = false
            }

            override fun onCancelled(g: GestureDescription?) {
                gesteEnCours = false
                Log.i(TAG, "geste annulé par Android")
            }
        }
        gesteEnCours = dispatchGesture(geste, fin, principal)
        if (!gesteEnCours) Log.w(TAG, "geste refusé par Android")
    }

    // ---- Touches --------------------------------------------------------------

    private fun touche(nom: String) {
        when (nom) {
            "retour" -> performGlobalAction(GLOBAL_ACTION_BACK)
            "accueil" -> performGlobalAction(GLOBAL_ACTION_HOME)
            "recents" -> performGlobalAction(GLOBAL_ACTION_RECENTS)
            "haut" -> fleche(Direction.HAUT)
            "bas" -> fleche(Direction.BAS)
            "gauche" -> fleche(Direction.GAUCHE)
            "droite" -> fleche(Direction.DROITE)
            "ok" -> ok()
            "lecture" -> media(KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE)
            "suivant" -> media(KeyEvent.KEYCODE_MEDIA_NEXT)
            "precedent" -> media(KeyEvent.KEYCODE_MEDIA_PREVIOUS)
            "avance" -> media(KeyEvent.KEYCODE_MEDIA_FAST_FORWARD)
            "recul" -> media(KeyEvent.KEYCODE_MEDIA_REWIND)
            "volume+" -> volume(AudioManager.ADJUST_RAISE)
            "volume-" -> volume(AudioManager.ADJUST_LOWER)
            "muet" -> volume(AudioManager.ADJUST_TOGGLE_MUTE)
            else -> Log.w(TAG, "touche inconnue : $nom")
        }
    }

    /**
     * Croix. Dans le lanceur lui-même (même appli que ce service), on lui
     * remet une vraie touche de croix : son interface Flutter est faite pour
     * ça, alors que l'arbre d'accessibilité de Flutter ne sait pas déplacer
     * le focus (`focusSearch` y est toujours vide : la croix ne faisait rien
     * à l'accueil avant le 6/12).
     *
     * Ailleurs, sans injection de touches (impossible sans root sur
     * Android 11) : on demande l'élément voisin à l'appli, et si elle ne sait
     * pas, on le cherche nous-mêmes d'après la position des éléments.
     */
    private fun fleche(sens: Direction) {
        val code = when (sens) {
            Direction.HAUT -> KeyEvent.KEYCODE_DPAD_UP
            Direction.BAS -> KeyEvent.KEYCODE_DPAD_DOWN
            Direction.GAUCHE -> KeyEvent.KEYCODE_DPAD_LEFT
            Direction.DROITE -> KeyEvent.KEYCODE_DPAD_RIGHT
        }
        if (toucheAuLanceur(code)) return
        val racine = racineActive() ?: return
        val actuel = racine.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
        if (actuel == null) {
            premierFocusable(racine)?.performAction(AccessibilityNodeInfo.ACTION_FOCUS)
            return
        }
        val direction = when (sens) {
            Direction.HAUT -> View.FOCUS_UP
            Direction.BAS -> View.FOCUS_DOWN
            Direction.GAUCHE -> View.FOCUS_LEFT
            Direction.DROITE -> View.FOCUS_RIGHT
        }
        val suivant = actuel.focusSearch(direction)
        if (suivant != null && suivant != actuel && suivant.performAction(AccessibilityNodeInfo.ACTION_FOCUS)) return
        val candidats = mutableListOf<AccessibilityNodeInfo>()
        parcourir(racine) { n -> if (n.isFocusable && n.isVisibleToUser && n != actuel) candidats += n }
        val i = Navigation.voisin(boite(actuel), candidats.map(::boite), sens) ?: return
        candidats[i].performAction(AccessibilityNodeInfo.ACTION_FOCUS)
    }

    /** OK : touche OK au lanceur ; ailleurs l'élément qui a le focus, sinon le pointeur. */
    private fun ok() {
        if (toucheAuLanceur(KeyEvent.KEYCODE_DPAD_CENTER)) return
        if (valider()) return
        if (curseur.visible) cliquer()
    }

    /**
     * Remet une touche à l'écran d'accueil quand c'est lui qui est devant
     * (même processus que ce service) ; faux sinon.
     */
    private fun toucheAuLanceur(code: Int): Boolean {
        val activite = MainActivity.devant ?: return false
        if (!activite.hasWindowFocus()) return false
        val t = SystemClock.uptimeMillis()
        for (action in intArrayOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP)) {
            activite.dispatchKeyEvent(
                KeyEvent(t, t, action, code, 0, 0, KeyCharacterMap.VIRTUAL_KEYBOARD, 0, 0, InputDevice.SOURCE_DPAD),
            )
        }
        return true
    }

    private fun premierFocusable(n: AccessibilityNodeInfo): AccessibilityNodeInfo? {
        if (n.isFocusable && n.isVisibleToUser) return n
        for (i in 0 until n.childCount) {
            val trouve = n.getChild(i)?.let(::premierFocusable)
            if (trouve != null) return trouve
        }
        return null
    }

    /** Clic sur l'élément qui a le focus, ou sur son premier parent cliquable. */
    private fun valider(): Boolean {
        var n = racineActive()?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
        while (n != null && !n.isClickable) n = n.parent
        return n?.performAction(AccessibilityNodeInfo.ACTION_CLICK) == true
    }

    /**
     * Remplit le champ de texte qui a le focus (recherche Netflix, YouTube…),
     * ou à défaut le premier champ visible, puis valide comme la touche
     * « Entrée » du clavier, pour lancer la recherche.
     */
    private fun ecrire(texte: String): Boolean {
        val racine = racineActive() ?: return false
        val champ = racine.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)?.takeIf { it.isEditable }
            ?: premier(racine) { it.isEditable && it.isVisibleToUser }
            ?: return false
        val args = Bundle().apply {
            putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, texte)
        }
        if (!champ.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)) return false
        champ.performAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_IME_ENTER.id)
        return true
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

    // ---- Arbre d'accessibilité -----------------------------------------------

    /** Racine de l'appli devant (pas nos fenêtres de pointeur ni de code). */
    private fun racineActive(): AccessibilityNodeInfo? = rootInActiveWindow

    /**
     * L'élément le plus profond sous ([x], [y]) qui vérifie [condition], dans
     * la fenêtre la plus haute qui contient ce point (une boîte de dialogue
     * passe avant l'appli derrière).
     */
    private fun noeudSous(
        x: Float,
        y: Float,
        condition: (AccessibilityNodeInfo) -> Boolean,
    ): AccessibilityNodeInfo? {
        val racines = windows
            .filter { it.type != AccessibilityWindowInfo.TYPE_ACCESSIBILITY_OVERLAY }
            .sortedByDescending { it.layer }
            .filter { w -> Rect().also(w::getBoundsInScreen).contains(x.toInt(), y.toInt()) }
            .mapNotNull { it.root }
            .ifEmpty { listOfNotNull(racineActive()) }
        for (r in racines) {
            profond(r, x, y, condition)?.let { return it }
        }
        return null
    }

    private fun profond(
        n: AccessibilityNodeInfo,
        x: Float,
        y: Float,
        condition: (AccessibilityNodeInfo) -> Boolean,
    ): AccessibilityNodeInfo? {
        if (!boite(n).contient(x, y)) return null
        for (i in n.childCount - 1 downTo 0) {
            val enfant = n.getChild(i) ?: continue
            profond(enfant, x, y, condition)?.let { return it }
        }
        return n.takeIf(condition)
    }

    private fun premier(n: AccessibilityNodeInfo, condition: (AccessibilityNodeInfo) -> Boolean): AccessibilityNodeInfo? {
        if (condition(n)) return n
        for (i in 0 until n.childCount) {
            n.getChild(i)?.let { premier(it, condition) }?.let { return it }
        }
        return null
    }

    private fun parcourir(n: AccessibilityNodeInfo, visite: (AccessibilityNodeInfo) -> Unit) {
        visite(n)
        for (i in 0 until n.childCount) n.getChild(i)?.let { parcourir(it, visite) }
    }

    private fun boite(n: AccessibilityNodeInfo): Boite {
        val r = Rect()
        n.getBoundsInScreen(r)
        return Boite(r.left, r.top, r.right, r.bottom)
    }

    companion object {
        private const val TAG = "VeilleuseTelecommande"

        /** Un défilement par quart de seconde au plus : chacun avance d'une page. */
        private const val ECART_DEFILEMENT_MS = 250L

        private val ACTIONS_DEFILEMENT = mapOf(
            ActionDefilement.HAUT to AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_UP,
            ActionDefilement.BAS to AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_DOWN,
            ActionDefilement.GAUCHE to AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_LEFT,
            ActionDefilement.DROITE to AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_RIGHT,
            ActionDefilement.AVANT to AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_FORWARD,
            ActionDefilement.ARRIERE to AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_BACKWARD,
        )
    }
}
