# IronLog sul home server

Da IronLog 5.0.0 l'app non usa più Supabase. Gira sul **home server** (lo stesso della Biblioteca) ed è servita su `/ironlog/`.
I dati stanno nel database SQLite del server, nel documento `ironlog/state`:
- ogni salvataggio crea una nuova versione;
- se due dispositivi salvano insieme, l'app mostra il conflitto e chiede quale versione tenere;
- vengono conservate le ultime 50 versioni e un backup giornaliero.

| Cosa | Prima (Supabase) | Ora (home server) |
|---|---|---|
| Accesso | email + password | **codice di accesso** (`token` in `config.json` del server) |
| Dati | tabella `user_data` | `GET/PUT /api/ironlog/doc/state` (versione + 409 sui conflitti) |
| Aggiornamenti da altri dispositivi | realtime | controllo ogni 15 s e quando riapri l'app |
| Notifica fine recupero | Edge Function `push` | `/api/ironlog/push/*` del server (Web Push con chiavi VAPID del server) |
| Senza connessione | — | l'app si apre lo stesso (ultima copia salvata) e sincronizza quando il server torna raggiungibile |

## 1. Prima di tutto: esporta i dati dalla vecchia app

Fallo **prima** di aggiornare, dalla vecchia IronLog (quella su Supabase):

**Profilo → Backup dati → ⬇️ Esporta JSON**

Salva il file in un posto sicuro, per esempio iCloud Drive o File sull'iPhone. È l'unico passaggio che porta i dati da Supabase al server.

## 2. Aggiorna il server (push)

Le notifiche push sono nel `server.js` della repo **biblioteca**. Quando quella pull request è su `main`, l'aggiornamento automatico (`HomeServer-Update`) copia il nuovo `server.js` e riavvia il server.

Al primo avvio il server aggiunge da solo a `config.json`:
- `vapid`: le chiavi per il Web Push. Non cambiarle: se cambiano, i dispositivi si riscrivono da soli al primo recupero.
- `vapidSubject`: un contatto `mailto:` o `https://` richiesto dai servizi push. Il default va bene; se vuoi, metti la tua email.

## 3. Installa IronLog sul server (una volta sola)

In PowerShell **come amministratore** sul PC del server:

1. Clona la repo in una cartella **diversa** da quella del server. La prima volta si apre il login di GitHub:
   ```powershell
   git clone https://github.com/mninic/IronLog.git C:\ironlog
   ```
2. Copia l'app nel server:
   ```powershell
   cd C:\ironlog
   powershell -ExecutionPolicy Bypass -File deploy\update-from-github.ps1 -Target C:\home-server -Force
   ```
   I file finiscono in `C:\home-server\apps\ironlog\`. Il server li vede subito, senza riavvio.
3. Aggiornamento automatico: ogni 5 minuti controlla GitHub e copia le novità di `main`. Ti chiede la password di Windows, non il PIN:
   ```powershell
   powershell -ExecutionPolicy Bypass -File deploy\install-update-task.ps1 -Target C:\home-server
   ```
   Il log è in `C:\home-server\logs\update-ironlog.log`.

Come per la Biblioteca, **non modificare i file direttamente in `C:\home-server\apps\ironlog`**. Se lo fai, l'aggiornamento si ferma e scrive un avviso nel log invece di sovrascriverli. Quando la modifica è su GitHub, rilancia il comando del punto 2.

## 4. Sull'iPhone

1. Con **Tailscale acceso**, apri in Safari `https://nome-pc.tuo-tailnet.ts.net/ironlog/`. È lo stesso indirizzo della Biblioteca, con `/ironlog/`.
2. Inserisci il **codice di accesso**, cioè il valore `token` in `C:\home-server\config.json`, e tocca **Collegati**.
3. **Profilo → Backup dati → ⬆️ Importa JSON** e scegli il file del punto 1. Conferma: i dati vengono caricati sul server.
4. **Condividi → Aggiungi alla schermata Home**. Elimina la vecchia icona di IronLog: è un'altra app, con un altro indirizzo e altri dati.
5. Apri IronLog dalla nuova icona. Al primo recupero accetta le **notifiche**: su iOS servono la 16.4 o successiva e l'app aggiunta alla Home.

Sugli altri dispositivi basta il punto 1 e il punto 2: i dati arrivano dal server.

## 5. Controlli

- **Profilo → Home server & Sync** deve dire "Collegato al home server" e mostrare la versione dei dati.
- Fai una modifica su un dispositivo: sull'altro compare entro circa 15 secondi.
- Avvia un recupero e blocca il telefono: la notifica arriva dal server.
- Quando tutto funziona da qualche giorno, puoi spegnere il progetto Supabase.

## Problemi

- **"Server non raggiunto"**: Tailscale è spento, oppure il PC è spento o in sospensione. I dati restano sul telefono e vengono inviati quando il server torna raggiungibile.
- **"Codice di accesso non valido"**: il token è cambiato. Vai in **Profilo → Scollega dal server** e ricollegati con il codice nuovo. I dati locali non si perdono.
- **Nessuna notifica**: controlla i permessi di notifica di IronLog in Impostazioni → Notifiche, e che il PC del server sia acceso. Nel log del server (`logs\server.log`) gli errori di invio compaiono come `push ironlog: ...`.
- **Recupero dati**: il server tiene le ultime 50 versioni (`GET /api/ironlog/doc/state/history`) e i backup giornalieri in `C:\home-server\backups\`.
