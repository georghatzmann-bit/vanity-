extends Node
## Autoload "Events": globale Signale. Nur hierueber reden Module miteinander.
signal toast(title: String, text: String, kind: String)          ## kind: info|ok|warn|bad|money|epic
signal say(who: String, text: String, seconds: float)            ## Sprechblase/Untertitel (z.B. "Leonie")
signal stunt(kind: String, points: int, text: String)            ## wheelie|stoppie|backflip|frontflip|whip|drift|air|nearmiss|speed
signal wheelie_live(meters: float, seconds: float, angle: float) ## laufend waehrend Wheelie, (0,0,0) am Ende
signal crash(impact: float, pos: Vector3)                        ## impact in m/s
signal respawned
signal money_changed(value: int, delta: int)
signal bike_config_changed                                       ## Moped gewechselt oder Teil/Farbe geaendert
signal mission_started(data: Dictionary)
signal mission_updated(data: Dictionary)
signal mission_ended(data: Dictionary, success: bool)
signal wanted_changed(level: int)                                ## 0..5
signal police_seen(amount: float)                                ## 0..1 Verdacht der Streife (HUD-Auge), 0 = niemand schaut
signal busted(fine: int)
signal speed_camera(kmh: float, limit: float, fine: int)
signal zone_entered(id: String, data: Dictionary)                ## Interaktionspunkte: haendler, werkstatt, mcdonalds, tankstelle, leonie, ...
signal zone_left(id: String)
signal passenger_changed(on: bool)
signal time_changed(hour: float)
signal weather_changed(kind: String)                             ## klar|wolkig|regen|nebel|gewitter
signal graphics_changed(preset: String)
signal net_status(text: String, ok: bool)
signal request_pause(on: bool)
