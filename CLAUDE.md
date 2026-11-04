# Holding Pattern (Roblox)

Design și context: D:\roblox_games\vault\games\test\
- GDD.md: ce construim. arhitectura.md: cum. roadmap.md: în ce ordine. atmosfera.md: lumină și sunet. origine.md: de ce.
- Documentația Roblox oficială: D:\roblox_games\vault\roblox-docs (API în reference/engine/*.yaml). Verifică API-urile acolo, nu ghici.

## Reguli
- Codul se editează DOAR în src/ (sincronizat cu Rojo). Nu modifica scripturi direct în Studio.
- MCP-ul Roblox Studio se folosește pentru: construit camere și recuzită în ServerStorage/Rooms, UI vizual, playtest, citit Output.
- Setările Lighting/SoundService și Remotes se pun în default.project.json.
- Luau cu --!strict; task.wait / task.spawn / task.delay, nu wait / spawn / delay.
- Serverul e autoritar pentru progres, entități, Malaise și moarte. Clientul doar randează și trimite input. Validează pe server tot ce vine de la client.
- Lucrează pe milestone-ul curent din roadmap.md. Nu adăuga feature-uri din milestone-uri viitoare.
- Pentru schimbări mari: plan întâi, implementare după confirmare.
- După fiecare pas: playtest, verifică Output, raportează ce merge și ce nu.
- Când decizi ceva diferit față de documentele din vault, spune explicit și propune actualizarea documentului.
