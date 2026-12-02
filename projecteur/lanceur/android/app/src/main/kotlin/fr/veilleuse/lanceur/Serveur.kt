package fr.veilleuse.lanceur

import android.util.Log
import org.json.JSONObject
import java.io.BufferedReader
import java.io.BufferedWriter
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.net.SocketException
import java.util.Collections
import kotlin.concurrent.thread

/**
 * Serveur de télécommande : TCP, un objet JSON par ligne (ADR 0027).
 *
 * Chaque téléphone a son fil. Rien ne passe avant l'appairage (jeton connu,
 * ou code affiché sur le projecteur). Les commandes acceptées sont remises à
 * [executer], qui renvoie la réponse éventuelle.
 */
class Serveur(
    private val port: Int,
    private val appairage: Appairage,
    private val nomAppareil: String,
    private val afficherCode: (String?) -> Unit,
    private val executer: (JSONObject) -> JSONObject?,
) {
    private var ecoute: ServerSocket? = null
    private val clients = Collections.synchronizedSet(mutableSetOf<Socket>())

    fun demarrer() {
        // Réutilisable : le service peut redémarrer avant que l'ancien port
        // soit libéré par le système.
        val s = ServerSocket().apply {
            reuseAddress = true
            bind(InetSocketAddress(port))
        }
        ecoute = s
        thread(name = "telecommande-ecoute", isDaemon = true) {
            while (!s.isClosed) {
                val client = try {
                    s.accept()
                } catch (e: SocketException) {
                    break
                }
                clients += client
                thread(name = "telecommande-client", isDaemon = true) { servir(client) }
            }
        }
    }

    fun arreter() {
        ecoute?.close()
        ecoute = null
        synchronized(clients) {
            clients.forEach { runCatching { it.close() } }
            clients.clear()
        }
    }

    private fun servir(client: Socket) {
        try {
            client.tcpNoDelay = true
            // Un téléphone muet plus de 2 minutes est parti (il envoie un
            // « ping » toutes les 30 s).
            client.soTimeout = 120_000
            val lecteur = BufferedReader(InputStreamReader(client.getInputStream(), Charsets.UTF_8))
            val ecrivain = BufferedWriter(OutputStreamWriter(client.getOutputStream(), Charsets.UTF_8))
            fun envoyer(o: JSONObject) {
                ecrivain.write(o.toString())
                ecrivain.write("\n")
                ecrivain.flush()
            }
            if (!appairer(lecteur, ::envoyer)) return
            while (true) {
                val ligne = lecteur.readLine() ?: break
                if (ligne.length > MAX_LIGNE) break
                val commande = runCatching { JSONObject(ligne) }.getOrNull() ?: continue
                val reponse = try {
                    executer(commande)
                } catch (e: Exception) {
                    Log.w(TAG, "commande ${commande.optString("t")} : $e")
                    JSONObject().put("t", "erreur").put("message", e.message ?: "erreur")
                }
                if (reponse != null) envoyer(reponse)
            }
        } catch (e: Exception) {
            Log.i(TAG, "téléphone parti : $e")
        } finally {
            afficherCode(null)
            clients -= client
            runCatching { client.close() }
        }
    }

    /** Vrai si le téléphone est reconnu (jeton) ou vient de donner le bon code. */
    private fun appairer(lecteur: BufferedReader, envoyer: (JSONObject) -> Unit): Boolean {
        val bonjour = lecteur.readLine()?.let { runCatching { JSONObject(it) }.getOrNull() }
            ?: return false
        if (bonjour.optString("t") != "bonjour") return false
        val jeton = bonjour.optString("jeton").ifEmpty { null }
        if (appairage.jetonValide(jeton)) {
            envoyer(ok(jeton!!))
            return true
        }
        val code = appairage.nouveauCode()
        afficherCode(code)
        envoyer(JSONObject().put("t", "code"))
        repeat(Appairage.ESSAIS_MAX) {
            val essai = lecteur.readLine()?.let { runCatching { JSONObject(it) }.getOrNull() }
                ?: return false
            if (essai.optString("t") == "code" && essai.optString("code") == code) {
                afficherCode(null)
                envoyer(ok(appairage.nouveauJeton()))
                return true
            }
            envoyer(JSONObject().put("t", "mauvais-code"))
        }
        envoyer(JSONObject().put("t", "refus"))
        return false
    }

    private fun ok(jeton: String) =
        JSONObject().put("t", "ok").put("jeton", jeton).put("nom", nomAppareil).put("version", VERSION)

    companion object {
        private const val TAG = "VeilleuseTelecommande"
        const val PORT = 8765
        const val VERSION = 1
        private const val MAX_LIGNE = 64 * 1024
    }
}
