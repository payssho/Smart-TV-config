package fr.veilleuse.lanceur

import android.content.SharedPreferences
import java.security.SecureRandom

/**
 * Appairage d'un téléphone (ADR 0027).
 *
 * Premier contact : le projecteur affiche un code à 4 chiffres, le téléphone
 * le renvoie et reçoit un jeton secret qu'il garde. Ensuite, le jeton suffit.
 * Cinq erreurs de code ferment la connexion. Les jetons sont gardés dans les
 * préférences du lanceur ; « oublier » les efface tous.
 */
class Appairage(private val prefs: SharedPreferences) {

    private val hasard = SecureRandom()

    fun jetonValide(jeton: String?): Boolean =
        jeton != null && jeton.length == 32 && jetons().contains(jeton)

    fun nouveauCode(): String = "%04d".format(hasard.nextInt(10000))

    /** Crée et garde un jeton pour un téléphone qui a donné le bon code. */
    fun nouveauJeton(): String {
        val octets = ByteArray(16).also(hasard::nextBytes)
        val jeton = octets.joinToString("") { "%02x".format(it) }
        prefs.edit().putStringSet(CLE, jetons() + jeton).apply()
        return jeton
    }

    fun oublierTout() {
        prefs.edit().remove(CLE).apply()
    }

    private fun jetons(): Set<String> = prefs.getStringSet(CLE, emptySet()) ?: emptySet()

    companion object {
        private const val CLE = "telecommande.jetons"
        const val ESSAIS_MAX = 5
    }
}
