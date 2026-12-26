extends RefCounted
## Momentaufnahme eines Mopeds. Physik schreibt; Modell, Fahrer, Sound, Effekte, HUD und Netz lesen nur.
var transform := Transform3D()          ## Rahmen. -Z = vorwaerts, Ursprung = Boden mittig zwischen den Raedern bei Stand
var velocity := Vector3.ZERO
var speed := 0.0                        ## m/s laengs (rueckwaerts negativ)
var angular := Vector3.ZERO
var lean := 0.0                         ## rad, + = rechts
var pitch := 0.0                        ## rad gegen Fahrbahn, + = Vorderrad hoch (Wheelie)
var steer := 0.0                        ## rad Lenkeinschlag, + = rechts
var throttle := 0.0
var brake_f := 0.0
var brake_r := 0.0
var clutch := 0.0                       ## 1 = gezogen
var rpm := 0.0
var rpm_max := 7000.0
var gear := 0                           ## 0 = Leerlauf
var engine_on := true
var limiter := false
var load := 0.0                         ## 0..1 Motorlast
var susp_f := 0.0                       ## Einfederung in m (0 = ausgefedert)
var susp_r := 0.0
var wheel_f := 0.0                      ## Raddrehwinkel rad
var wheel_r := 0.0
var spin_r := 0.0                       ## Schlupf Hinterrad m/s (Burnout)
var slip_side := 0.0                    ## seitliches Rutschen hinten m/s
var contact_f := false
var contact_r := false
var pos_f := Vector3.ZERO               ## Aufstandspunkte Welt
var pos_r := Vector3.ZERO
var surface_f := "asphalt"              ## asphalt|cobble|concrete|grass|gravel|dirt|forest|metal
var surface_r := "asphalt"
var airborne := false
var air_time := 0.0
var wheelie := false
var stoppie := false
var scrape := 0.0                       ## 0..1 das Heck kratzt auf der Strasse (Wheelie ueber den Kipppunkt). Wird nicht uebertragen: bei anderen Spielern aus Winkel und Moped errechnet (bike.gd _process)
var wheelie_art := ""                   ## womit das Vorderrad hochkam: "gas" | "kupplung" | "" (kein Wheelie)
var clutch_kick := 0.0                  ## 0..1 Kupplung ist gerade geschnalzt (Schlag im Antrieb), klingt in 0,4 s ab. Fuer Kamera, Ton, Rauch, Verschleiss
var shift_hint := 0.0                   ## 0..1 Handschaltung: Zeit zum Hochschalten (Drehzahl-Blitz); bei Automatik immer 0
var automatik := true                   ## false = Handschaltung
var nitro := 0.0                        ## 0..1 aktiv
var crashed := false
var body_x := 0.0                       ## Fahrer-Gewicht seitlich -1..1
var body_z := 0.0                       ## Fahrer-Gewicht laengs, + = nach hinten
var hocke := 0.0                        ## Springen: 1 = tief in den Federn, -1 = gerade abgedrueckt, ganz gestreckt
var kunst := ""                         ## laeuft gerade: "wheelie" | "scrape" | "stoppie" | "drift" | "burnout" | "sprung" | "" (kunst.gd). Wird nicht uebertragen
var kunst_m := 0.0                      ## Meter davon. Bleibt nach dem Ende stehen, bis das naechste anfaengt
var kunst_s := 0.0                      ## Sekunden davon
var kunst_rekord := false               ## gerade weiter (Burnout: laenger) als je zuvor
var trick := ""                         ## "", "superman", "nohander", "tabletop" ...
var elektro := false                    ## E Ride: dann gelten akku, fahrstufe und spann, Drehzahl und Gang sagen nichts
var stufenlos := false                  ## Roller mit Riemen (vario.gd): kein Gang, keine Kupplung, die Drehzahl zaehlt wie sonst
var akku := 1.0                         ## 0..1
var tank := -1.0                        ## 0..1 Benzin im Tank, -1 = kein Tank (E Ride). Schreibt nur tank.gd
var reserve := false                    ## faehrt auf Reserve: Hahn umgelegt (Simson, Beta) oder die Lampe leuchtet (Jetforce, Ninja)
var fahrstufe := "sport"                ## eco | sport | race
var spann := 0.0                        ## 0..1 Ring im Tacho: Kraft fuer den Schub (Umschalt + W)
var laedt := false                      ## haengt am Strom
var headlight := true
var brake_light := false
var horn := false
