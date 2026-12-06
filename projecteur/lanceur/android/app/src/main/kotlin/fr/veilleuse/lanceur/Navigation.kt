package fr.veilleuse.lanceur

/**
 * Décisions de la télécommande qui ne dépendent pas d'Android : où va le
 * focus, quelle action de défilement demander, où poser un glissement. Gardées
 * à part pour être testées sur la JVM (`app/src/test`), sans projecteur.
 */

/** Rectangle à l'écran, en pixels (bords gauche, haut, droit, bas). */
data class Boite(val g: Int, val h: Int, val d: Int, val b: Int) {
    val cx: Float get() = (g + d) / 2f
    val cy: Float get() = (h + b) / 2f
    val aire: Long get() = (d - g).toLong().coerceAtLeast(0) * (b - h).toLong().coerceAtLeast(0)

    fun contient(x: Float, y: Float) = x >= g && x < d && y >= h && y < b
}

/** Sens d'une flèche ou d'un défilement : « bas » montre ce qui est plus bas. */
enum class Direction {
    HAUT, BAS, GAUCHE, DROITE;

    val verticale: Boolean get() = this == HAUT || this == BAS

    companion object {
        fun depuis(nom: String): Direction? = when (nom) {
            "haut" -> HAUT
            "bas" -> BAS
            "gauche" -> GAUCHE
            "droite" -> DROITE
            else -> null
        }
    }
}

/** Actions de défilement qu'un élément de l'arbre d'accessibilité annonce. */
enum class ActionDefilement { HAUT, BAS, GAUCHE, DROITE, AVANT, ARRIERE }

object Navigation {

    /**
     * Repli de la croix quand l'appli ne sait pas trouver seule l'élément
     * voisin (`focusSearch` vide) : parmi [candidats], celui qui est dans la
     * [direction] depuis [depart], le plus proche dans l'axe, en pénalisant
     * l'écart de côté. Renvoie son indice, ou null s'il n'y a rien par là.
     */
    fun voisin(depart: Boite, candidats: List<Boite>, direction: Direction): Int? {
        var meilleur: Int? = null
        var score = Float.MAX_VALUE
        candidats.forEachIndexed { i, c ->
            if (c == depart) return@forEachIndexed
            // Distance dans l'axe : bord à bord, pour qu'une grande tuile
            // voisine ne paraisse pas plus loin qu'une petite.
            val axe = when (direction) {
                Direction.HAUT -> depart.h - c.b
                Direction.BAS -> c.h - depart.b
                Direction.GAUCHE -> depart.g - c.d
                Direction.DROITE -> c.g - depart.d
            }.toFloat()
            // Un léger chevauchement est toléré (tuiles qui se touchent),
            // pas un élément franchement de l'autre côté.
            val centre = when (direction) {
                Direction.HAUT -> c.cy < depart.cy
                Direction.BAS -> c.cy > depart.cy
                Direction.GAUCHE -> c.cx < depart.cx
                Direction.DROITE -> c.cx > depart.cx
            }
            if (!centre || axe < -TOLERANCE) return@forEachIndexed
            val cote = if (direction.verticale) {
                ecart(depart.g, depart.d, c.g, c.d)
            } else {
                ecart(depart.h, depart.b, c.h, c.b)
            }
            val s = axe.coerceAtLeast(0f) + 3f * cote
            if (s < score) {
                score = s
                meilleur = i
            }
        }
        return meilleur
    }

    /** Écart entre deux segments [a1, a2] et [b1, b2] ; 0 s'ils se recouvrent. */
    private fun ecart(a1: Int, a2: Int, b1: Int, b2: Int): Float = when {
        b2 < a1 -> (a1 - b2).toFloat()
        b1 > a2 -> (b1 - a2).toFloat()
        else -> 0f
    }

    /**
     * Action d'accessibilité à demander pour défiler dans [direction], selon
     * celles que l'élément annonce. Les actions directionnelles d'abord ;
     * sinon « avant » / « arrière », seulement si l'élément défile dans le bon
     * axe : une rangée horizontale de Netflix annonce aussi « avant », qui la
     * ferait glisser de côté quand on veut descendre.
     *
     * [horizontal] : vrai ou faux si l'axe est connu (liste, grille, classe),
     * null sinon (on suppose alors un défilement vertical, le plus courant).
     */
    fun actionDefilement(
        direction: Direction,
        actions: Set<ActionDefilement>,
        horizontal: Boolean?,
    ): ActionDefilement? {
        val directe = when (direction) {
            Direction.HAUT -> ActionDefilement.HAUT
            Direction.BAS -> ActionDefilement.BAS
            Direction.GAUCHE -> ActionDefilement.GAUCHE
            Direction.DROITE -> ActionDefilement.DROITE
        }
        if (directe in actions) return directe
        val bonAxe = if (direction.verticale) horizontal != true else horizontal == true
        if (!bonAxe) return null
        val generique = when (direction) {
            Direction.BAS, Direction.DROITE -> ActionDefilement.AVANT
            Direction.HAUT, Direction.GAUCHE -> ActionDefilement.ARRIERE
        }
        return generique.takeIf { it in actions }
    }

    /**
     * Axe d'un élément qui défile, d'après sa grille (lignes × colonnes) et
     * son nom de classe ; null si on ne sait pas.
     */
    fun horizontal(lignes: Int?, colonnes: Int?, classe: String?): Boolean? {
        if (lignes != null && colonnes != null) {
            if (lignes == 1 && colonnes > 1) return true
            if (colonnes == 1 && lignes > 1) return false
        }
        val c = classe ?: return null
        return when {
            c.contains("HorizontalScrollView") || c.contains("ViewPager") -> true
            c.contains("ScrollView") || c.contains("ListView") || c.contains("GridView") -> false
            else -> null
        }
    }

    /**
     * Glissement du doigt pour défiler en [direction] depuis ([x], [y]) sur un
     * écran [largeur] × [hauteur] : le doigt va à l'opposé (« bas » : il monte)
     * et tout le trajet tient dans l'écran. Renvoie départ et arrivée.
     */
    fun glissement(
        direction: Direction,
        x: Float,
        y: Float,
        largeur: Int,
        hauteur: Int,
        force: Float,
    ): FloatArray {
        val dist = (if (direction.verticale) hauteur else largeur) * 0.3f * force.coerceIn(0.2f, 2f)
        val (dx, dy) = when (direction) {
            Direction.BAS -> 0f to -dist
            Direction.HAUT -> 0f to dist
            Direction.DROITE -> -dist to 0f
            Direction.GAUCHE -> dist to 0f
        }
        val x0 = caler(x, dx, largeur)
        val y0 = caler(y, dy, hauteur)
        return floatArrayOf(x0, y0, x0 + dx, y0 + dy)
    }

    private fun caler(depart: Float, delta: Float, taille: Int): Float {
        val bas = 1f + maxOf(0f, -delta)
        val haut = taille - 1f - maxOf(0f, delta)
        return if (bas <= haut) depart.coerceIn(bas, haut) else taille / 2f
    }

    private const val TOLERANCE = 8
}
