package fr.veilleuse.lanceur

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Décisions de la télécommande, sans Android ni projecteur (ADR 0029). */
class NavigationTest {

    // Une grille de tuiles 200 × 100, espacées de 20 px :
    //   a b c
    //   d e f
    private val a = Boite(0, 0, 200, 100)
    private val b = Boite(220, 0, 420, 100)
    private val c = Boite(440, 0, 640, 100)
    private val d = Boite(0, 120, 200, 220)
    private val e = Boite(220, 120, 420, 220)
    private val f = Boite(440, 120, 640, 220)
    private val grille = listOf(a, b, c, d, e, f)

    @Test
    fun `la croix va à la tuile voisine dans chaque sens`() {
        assertEquals(1, Navigation.voisin(e, grille, Direction.HAUT)) // b
        assertEquals(3, Navigation.voisin(e, grille, Direction.GAUCHE)) // d
        assertEquals(5, Navigation.voisin(e, grille, Direction.DROITE)) // f
        assertEquals(4, Navigation.voisin(b, grille, Direction.BAS)) // e
    }

    @Test
    fun `rien au bord de la grille`() {
        assertNull(Navigation.voisin(a, grille, Direction.HAUT))
        assertNull(Navigation.voisin(a, grille, Direction.GAUCHE))
        assertNull(Navigation.voisin(f, grille, Direction.DROITE))
        assertNull(Navigation.voisin(f, grille, Direction.BAS))
    }

    @Test
    fun `vers le bas, la tuile en face passe avant une plus proche mais de côté`() {
        val enFace = Boite(220, 300, 420, 400)
        val deCote = Boite(700, 240, 900, 340)
        assertEquals(0, Navigation.voisin(b, listOf(enFace, deCote), Direction.BAS))
    }

    @Test
    fun `des tuiles qui se touchent restent voisines`() {
        val gauche = Boite(0, 0, 100, 100)
        val droite = Boite(96, 0, 196, 100)
        assertEquals(0, Navigation.voisin(gauche, listOf(droite), Direction.DROITE))
    }

    @Test
    fun `défilement, l'action directionnelle d'abord`() {
        val toutes = ActionDefilement.entries.toSet()
        assertEquals(ActionDefilement.BAS, Navigation.actionDefilement(Direction.BAS, toutes, null))
        assertEquals(ActionDefilement.GAUCHE, Navigation.actionDefilement(Direction.GAUCHE, toutes, false))
    }

    @Test
    fun `défilement, avant et arrière seulement dans le bon axe`() {
        val generiques = setOf(ActionDefilement.AVANT, ActionDefilement.ARRIERE)
        // Liste verticale (ou axe inconnu) : bas = avant, haut = arrière.
        assertEquals(ActionDefilement.AVANT, Navigation.actionDefilement(Direction.BAS, generiques, false))
        assertEquals(ActionDefilement.ARRIERE, Navigation.actionDefilement(Direction.HAUT, generiques, null))
        // Rangée horizontale de Netflix : elle ne doit pas glisser de côté
        // quand on veut descendre.
        assertNull(Navigation.actionDefilement(Direction.BAS, generiques, true))
        assertEquals(ActionDefilement.AVANT, Navigation.actionDefilement(Direction.DROITE, generiques, true))
        assertNull(Navigation.actionDefilement(Direction.DROITE, generiques, null))
    }

    @Test
    fun `défilement, rien quand l'élément ne sait que reculer`() {
        assertNull(Navigation.actionDefilement(Direction.BAS, setOf(ActionDefilement.ARRIERE), false))
    }

    @Test
    fun `axe d'une liste d'après sa grille ou sa classe`() {
        assertEquals(true, Navigation.horizontal(1, 12, null))
        assertEquals(false, Navigation.horizontal(30, 1, null))
        assertEquals(true, Navigation.horizontal(null, null, "android.widget.HorizontalScrollView"))
        assertEquals(false, Navigation.horizontal(null, null, "android.widget.ScrollView"))
        assertEquals(false, Navigation.horizontal(-1, -1, "android.widget.GridView"))
        assertNull(Navigation.horizontal(null, null, "androidx.recyclerview.widget.RecyclerView"))
    }

    @Test
    fun `le glissement tient dans l'écran et va à l'opposé du sens`() {
        // Pointeur tout en haut, on veut descendre : le doigt monte, donc le
        // départ est repoussé assez bas pour que le trajet tienne.
        val p = Navigation.glissement(Direction.BAS, 640f, 5f, 1280, 720, 1f)
        assertArrayEquals(floatArrayOf(640f, 217f, 640f, 1f), p, 0.5f)
        val q = Navigation.glissement(Direction.DROITE, 640f, 360f, 1280, 720, 0.5f)
        assertArrayEquals(floatArrayOf(640f, 360f, 448f, 360f), q, 0.5f)
    }
}
