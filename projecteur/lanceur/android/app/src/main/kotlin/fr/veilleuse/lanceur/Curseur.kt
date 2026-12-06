package fr.veilleuse.lanceur

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PixelFormat
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.TextView

/**
 * Ce que le service dessine par-dessus les autres applis, sans permission
 * spéciale (fenêtre d'accessibilité) : le pointeur du mode souris, et le code
 * d'appairage. Rien ne capte le toucher ni le focus.
 */
class Curseur(private val context: Context) {

    private val fenetres = context.getSystemService(WindowManager::class.java)
    private val principal = Handler(Looper.getMainLooper())
    private val masquer = Runnable { cacherPointeur() }

    private var pointeur: View? = null
    private var code: View? = null

    var x = 0f
        private set
    var y = 0f
        private set

    /** Taille de l'écran réel, en pixels. */
    fun ecran(): Pair<Int, Int> {
        val b = fenetres.currentWindowMetrics.bounds
        return b.width() to b.height()
    }

    val visible: Boolean get() = pointeur != null

    /**
     * Vrai dès que le pointeur a été placé une fois : caché après 6 s, il
     * garde sa position et réapparaît au même endroit.
     */
    var place = false
        private set

    /** Déplace le pointeur (et l'affiche) ; il se cache après 6 s d'inaction. */
    fun deplacer(dx: Float, dy: Float) {
        reveler()
        val (l, h) = ecran()
        x = (x + dx).coerceIn(0f, l - 1f)
        y = (y + dy).coerceIn(0f, h - 1f)
        pointeur?.let { fenetres.updateViewLayout(it, parametres(RAYON * 2, RAYON * 2, x - RAYON, y - RAYON)) }
    }

    /**
     * Montre le pointeur à sa dernière position (au centre la première fois)
     * et repousse le moment où il se cache.
     */
    fun reveler() {
        val (l, h) = ecran()
        if (!place) {
            x = l / 2f
            y = h / 2f
            place = true
        }
        // L'écran a pu changer de taille depuis (sortie HDMI) : on reste dedans.
        x = x.coerceIn(0f, l - 1f)
        y = y.coerceIn(0f, h - 1f)
        if (pointeur == null) montrerPointeur()
        principal.removeCallbacks(masquer)
        principal.postDelayed(masquer, 6_000)
    }

    fun cacherPointeur() {
        pointeur?.let { runCatching { fenetres.removeView(it) } }
        pointeur = null
    }

    fun afficherCode(texte: String?) {
        code?.let { runCatching { fenetres.removeView(it) } }
        code = null
        if (texte == null) return
        val vue = TextView(context).apply {
            text = "Code télécommande : $texte"
            textSize = 28f
            setTextColor(Color.rgb(0xEE, 0xE7, 0xDA))
            setBackgroundColor(Color.argb(0xE6, 0x18, 0x1D, 0x2B))
            setPadding(48, 28, 48, 28)
        }
        val p = parametres(WindowManager.LayoutParams.WRAP_CONTENT, WindowManager.LayoutParams.WRAP_CONTENT, 0f, 64f)
        p.gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
        fenetres.addView(vue, p)
        code = vue
    }

    fun fermer() {
        principal.removeCallbacks(masquer)
        cacherPointeur()
        afficherCode(null)
    }

    private fun montrerPointeur() {
        val vue = object : View(context) {
            private val bord = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = 4f
                color = Color.rgb(0xFF, 0xB4, 0x5E)
            }
            private val coeur = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb(0xB0, 0xFF, 0xB4, 0x5E)
            }

            override fun onDraw(toile: Canvas) {
                toile.drawCircle(RAYON.toFloat(), RAYON.toFloat(), RAYON - 4f, bord)
                toile.drawCircle(RAYON.toFloat(), RAYON.toFloat(), 6f, coeur)
            }
        }
        fenetres.addView(vue, parametres(RAYON * 2, RAYON * 2, x - RAYON, y - RAYON))
        pointeur = vue
    }

    private fun parametres(l: Int, h: Int, px: Float, py: Float) = WindowManager.LayoutParams(
        l, h,
        WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
            WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
        PixelFormat.TRANSLUCENT,
    ).apply {
        gravity = Gravity.TOP or Gravity.START
        this.x = px.toInt()
        this.y = py.toInt()
    }

    companion object {
        private const val RAYON = 22
    }
}
