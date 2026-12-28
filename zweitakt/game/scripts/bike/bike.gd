extends RigidBody3D
## Zweirad-Simulation (kein Autocontroller). Ein starrer Koerper mit 6 Freiheitsgraden, dazu je Rad: Federweg, ungefederte
## Masse, Raddrehung und Reifenverformung. Intern rund 480 Hz (Teilschritte je Physik-Takt, laeuft mit 60 und 120 Takten/s), Strahlen mit 120 Hz.
## Jolt kuemmert sich nur um harte Zusammenstoesse des Rahmens (Waende, Autos, lose Teile).
##
## SO LENKT ES (0.2.2, Masse mit Blick, alles in lenkung.gd): Taste = Wunsch nach KURVE (_druck waechst mit dem Halten, zwei Stufen) -> die Nase dreht weich hinterher (lenk.gier) -> das Moped legt sich als schwere Masse dahinter (lenk.lage), der Koerper geht vorneweg (lenk.koerper).
##   Tippen aendert die Spur ein wenig, etwa eine Sekunde halten ist normales Abbiegen (rund 22 Grad schraeg), weiter halten gibt alles. Loslassen: sie laeuft parallel zur Strasse aus (strassenblick.gd), nie zur Mitte hin.
##   Gas und Lenken gehen immer zusammen: Die Lenkung nimmt nie Gas weg (27.12.). Wer zu schnell ist, faehrt einen weiteren Bogen.
##   Die Reifen halten seitlich mehr als laengs (QUER): Wer die Taste haelt, faehrt den kleinsten Kreis, den das Tempo hergibt, und rutscht dabei nicht weg.
##   Gieren und Rollen werden bei Bodenkontakt direkt gefuehrt (Kernschleife in _takt), gedreht wird um das Hinterrad: es laeuft in der Spur nach.
##   Federn, Haftung, Drift, Bordstein und Sprung rechnen echt weiter. Der Lenker folgt dem, was das Vorderrad gerade braucht.
##   Ohne Taste haelt das Moped seinen Kurs (_kurs), auch am Hang und nach Schlaegen. Hauswand flach getroffen: crash.gd laesst es abprallen.
##
## WICHTIGSTE STELLSCHRAUBEN (Rest: data/parts.json -> engine.gd DEF)
##   LENKUNG       alle Werte stehen in lenkung.gd (ARTEN = Ruhig, Normal, Direkt). KURVE_SCHNELL = so viel davon bleibt ueber 90 km/h
##   DREH_MAX      schneller dreht es sich nie (rad/s) · S_LANGSAM = im Schritttempo so viel flotter (Anteil)
##   ENGER         so viel enger geht es mit gezogener Bremse · AUFRICHT = Schraeglage je m/s, die beim Bremsen bis zum Stand hoechstens bleibt · QUER = Seitenhaftung im Verhaeltnis zur Laengshaftung (die Taste soll Kurve heissen, nicht Rutschen)
##   EINRAD_AY     dasselbe auf einem Rad (Wheelie, Stoppie): das ganze Moped lehnt sich hoechstens so weit (2,9 = rund 16 Grad) in einen weiten Bogen, EINRAD_DREH hoechstens so schnell (rad/s), EINRAD_W so traege folgt es der Taste (1/s, kleiner = ruhiger)
##   KURVE_ZUG     Vollgas in der Kurve: staerker zieht es dabei nicht (m/s2), sonst traegt es starke Mopeds hinaus. Nicht bei "Echt", nicht im Wheelie
##   KANTE_NICK    Bordstein: schneller nickt das Moped dabei nicht · WAND_T/WAND_ROLL = nach einer gestreiften Wand richtet es sich so lange (s) nur so schnell (rad/s) auf und wird nie schneller als davor
##   HECK          so viel Last (Anteil) bleibt beim Bremsen auf dem Hinterrad: kein ungewollter Stoppie · STUFE_G = so hart stoesst ein Bordstein hoechstens (m/s2), kleine Raeder (SR50) bis 1,25 mal so hart
##   KURS_K        wie fest ohne Eingabe der Kurs gehalten wird (1/s) · FUEHR = wie steif Gieren/Rollen gefuehrt werden (1/s, weniger = mehr Schuetteln)
##   ROLLT         im Stand (unter dem ersten Wert, m/s) dreht Lenken nur den Lenker · BO_* = BURNOUT: W und S zusammen im Stand (_burnout)
##   WHEELIE = umgekehrtes Pendel um das Hinterrad (_wheelie), KEIN Zielwinkel: Zug hebt, Schwerkraft zieht vor dem Kipppunkt nach vorn und dahinter nach hinten. Alle Werte in rad/s2 (Drehbeschleunigung), sonst steht es dabei
##   WH_AUF        so schnell hebt W hoechstens (starker Motor) · WH_AUF_TIEF = dasselbe weit unter dem Kipppunkt
##   WH_LAST       so viel Zug geht schon fuers Halten drauf, wenn der Motor schwach ist (kraft bis 0,50) · WH_LAST_R = dasselbe ab kraft 0,75 · WH_AB = so zieht es ohne Gas nach vorn
##   Die Schwerkraft rechnet echt: Gewicht x Abstand zum Hinterrad, der Zug echt: Moment x Uebersetzung x Hoehe. Beides wie Motor.hebt(), darum zeigt die Werkstatt dasselbe. Nichts wird je Moped gerade gebogen
##   WH_D_NAH      dazu Daempfung rund um den Kipppunkt (voll bis WH_NAH rad, weg ab WH_FERN): dort schwebt es. DAS ist die Schwierigkeit: mehr = leichter
##   WH_D/_AB      Daempfung (1/s) ueberall / dazu beim Sinken (setzt weich auf)
##   WH_UNRUHE     so stark ruetteln Strasse und Wind am Gleichgewicht: es steht nie von allein still
##   WH_NERVOES    sehr starke Mopeds und E Ride verlieren zwischen 1 und 4 s auf dem Hinterrad diesen Anteil von WH_D_NAH: mehr = schwerer zu halten. Schwaechere merken nichts davon. (Mehr WH_UNRUHE dort taugt nicht: das wirft auch den schnellen Fahrer ab)
##   WH_BREMS      S zieht das Vorderrad runter, baut sich in WH_BREMS_T Sekunden auf (antippen = ein paar Grad) · WH_GAS_T = so lange (s) braucht das Gas im Wheelie
##   WH_TIEF       hinter dem Kipppunkt zieht es hoechstens so stark nach hinten (rad/s2), den Rest gleicht der Fahrer aus: dort sinkt sie langsam auf das Heck · WH_GAS_TIEF = so viel legt Vollgas dort drauf
##   SC_*          SCRAPE: Das Heck setzt auf (heck.gd misst Winkel und Stelle am Modell) und kratzt (_kratzen). SC_REIB = Reibung (mal G) · SC_QUER = mehr Schraeglage geht dabei nicht lange gut
##   UE_*          DARUEBER HINAUS: UE_KIPPT = so schnell kippt sie zwischen Kipppunkt und Heck hoechstens weiter (weniger = mehr Zeit) · UE_WEG = erst bei diesem Winkel faellt man nach hinten · UE_STEIGT = so schnell geht es mit W dorthin (weniger = mehr Zeit) · UE_SINKT = so sinkt sie ohne W zurueck aufs Heck · UE_HOLT = so schnell holt S sie herunter
##   WH_LUFT       hebt auch das Hinterrad so lange (s) ab, ist der Wheelie vorbei und sie fliegt normal (kein Salto ueber Rampen)
##   SCHN_LANG/_KURZ  Kupplung von Hand (_sauber): so lange (s) muss ein schwaches / ein starkes Moped sie ziehen, damit der Schnalzer voll wirkt. Dazwischen stufenlos nach kraft. In der Luft mindestens SCHN_LUFT
##   SCHN_FOLGE    das wievielte Schnalzen ohne Aufsetzen bringt wie viel. Von vorn, wenn das Vorderrad unten war und SCHN_RUHE s um sind · SCHN_HEISS = so viel Waerme je hartem Schnalzer, ab 1 rutscht sie (motor.rutscht) · WH_LEER = so sinkt es bei gezogener Kupplung (rad/s2)
##   TIPP_T        Umschalt so kurz (s) gedrueckt = antippen: Wheelie-Modus an oder aus (E Ride, Roller, Einstellung "Kupplung beim Wheelie: Macht der Fahrer"). Sonst ist Umschalt beim Benziner die Kupplung von Hand
##   WM_*          Wheelie-Modus beim Benziner: Gas genuegt. Er zieht die Kupplung selbst, bis der Motor WM_DREHT (Anteil der Hoechstdrehzahl) hat oder WM_ZIEH Sekunden um sind, und laesst sie schnalzen. WM_PAUSE = Atempause bis zum naechsten Hopser, WM_LOHNT = so viel Schwung (rad/s) muss herauskommen, sonst laesst er es. WM_GUT = ab hier wird es ein richtiger Hopser
##   POPP_T        Kupplung schnalzen (_knall): sie rutscht hoechstens so lange (s) und gibt dabei weiter, was sie haelt (kupplung_nm), hoechstens was der Reifen traegt. Den Rest macht der Schwung der Kurbelwelle
##   FANG_*        Vorderrad kommt nur vom Gas hoch, ohne Kupplung (sehr stark, E Ride): bei Leicht und Normal liegt der Fahrer vorn drauf. Ab FANG_AB (rad) drueckt er mit FANG_K je rad dagegen (um 15 PS nur mit dem Anteil FANG_W, damit das Rad auch dort sichtbar kommt) · FANG_V = ueber 60 km/h drueckt er es ganz runter
##   STOPPIE       ab ST_V (m/s) mit Umschalt + S (_stoppie). ST_HOCH/ST_OBEN = so schnell steigt das Heck unten/oben, solange S gehalten wird · ST_SINKT = so langsam sinkt es losgelassen (kleiner = leichter) · ST_AB = mit W · ST_ZONE = so breit ist die Zone, in der es schwebt
##   ST_WEG        so weit (rad) ueber dem Kipppunkt geht es ueber den Lenker (Leicht nie) · ST_A = Bremsen dabei (m/s2): beim Hochholen, oben mit S, oben ohne S
##   LEHNEN_H/V    so weit rutscht der Fahrer nach hinten/vorn (m) -> verschiebt den Schwerpunkt
##   SPRINGEN (_springen, Taste "springen"): druecken = in die Federn, loslassen = abdruecken, von allein nach SP_HALT s. SP_H = Hoehe (m) beider Raeder mit voll gedrueckten Federn: leicht (bis 85 kg) / schwer (ab 148 kg)
##   SP_TIPP       kurz angetippt kommt davon nur dieser Anteil, mindestens SP_KLEIN m (reicht fuer den Bordstein) · SP_LADEN = so lange (s), bis die Federn voll gedrueckt sind · SP_AB = so lange (s) drueckt der Fahrer ab
##   SP_PAUSE      so lange (s) nach der Landung geht kein neuer Sprung · SP_WEICH = so viel (m/s2) fangen die Beine beim Landen ab, SP_FANG = so viel schon auf den letzten Zentimetern davor · SP_RAMPE = steigt sie schon schneller (m/s), kommt nur die Hoehe des Sprungs dazu
##   WHIP_AB       zwischen diesen Flugzeiten (s) waechst, wie weit Lenken das Heck in der Luft quer stellt. Kleine Spruenge und Huepfer bleiben gerade (WHIP_KLEIN), ueber hohe Rampen geht der ganze Whip (WHIP_GROSS)
##   WHIP_TEMPO    so ruhig schwingt es herum (je Sekunde, 1,0 = 54 Grad) · WHIP_HEIM = ab so viel Sekunden vor dem Boden holt der Fahrer sie gerade, auch mit gehaltener Taste: jeder Whip ist landbar
##   FLIP_MOMENT   Kraft fuer Flips in der Luft (Nm), FLIP_RATE = Ziel-Drehrate (rad/s)
##   BODEN         Haftung trocken/nass, Rollwiderstand, Rauheit je Untergrund
##   FELGE_AB      ab so viel Eindruecken (m) schlaegt der Reifen bis auf die Felge durch: wird hart und federt kaum zurueck (FELGE_WEG = so viel vom Rueckstoss ist weg). Nur harte Landungen
##   ANSCHLAG      Daempfung im letzten Stueck Federweg (Ns/m): Gummipuffer. Beides zusammen: Landung aus 2,5 m sitzt, statt wie ein Gummiball zu springen
##   KT, CT        Reifenfeder/-daempfer radial · KAPPA_P/ALPHA_Q Schlupf laengs/quer beim Haftungsmaximum · RUTSCH Resthaftung im Rutschen
##   SCHIEB_V      so schnell (m/s) schiebst du ein liegengebliebenes Moped mit den Fuessen, Gas halten; der Berg wird fast ganz ausgeglichen
##   ZIEHEN        so stark zieht das Moped mit ganz verbogenem Lenker von selbst zur Seite (faktor "zieht" = 1), Anteil der vollen Lenkung
##   FLATTERN      so weit (rad je m Hoehenschlag) zittert der Lenker bei eierndem Vorderrad
##   KLEMMT/GREIF  so lange steht er nach einem Kolbenklemmer, wenn verschleiss.gd nichts anderes sagt · nach GREIF s zieht der Fahrer selbst die Kupplung · FEST Reibmoment eines festen Kolbens am Kurbeltrieb in Nm
##
## NUR LESEN, fuer HUD, Klang und Effekte (alle 0..1, wenn nicht anders gesagt):
##   boost Ladedruck Turbo · abblasen Turbo-Ventil zischt · duese Schub Strahltriebwerk · sprung Huepf-Zylinder feuert · flamme Feuer am Auspuff
##   st.clutch_kick Schlag im Antrieb beim Kupplung-Schnalzen: springt auf 0,12..1 und faellt in 0,4 s linear auf 0. Verschleiss: die steigende Flanke
##     (oder motor.knall_neu > 0, nur einen Takt lang) = ein Schlag auf Kupplung und Kette, Wert = Haerte. motor.kratzt 0..1 = Gang ohne Kupplung reingedrueckt
##   verschleiss   Kind-Knoten fuer Pannen (verschleiss.gd). Er meldet ueber faktoren(f), was kaputt ist; faktoren() ohne Angabe = gerade geltende Werte
##   hitze Motorwaerme (0,6 normal, ab 0,93 gelb, 1,0 klemmt) · klemmer Restzeit in s, bis er wieder laeuft · nitro_fill Vorrat (Nitro, Rakete, Kerosin, Druckluft)

const Motor := preload("res://scripts/bike/engine.gd")
const Elektro := preload("res://scripts/bike/elektro.gd")
const Vario := preload("res://scripts/bike/vario.gd")
const Strom := preload("res://scripts/bike/strom.gd")
const Tank := preload("res://scripts/bike/tank.gd")
const BikeState := preload("res://scripts/bike/bike_state.gd")
const Eingabe := preload("res://scripts/core/input_setup.gd")
const Crash := preload("res://scripts/bike/crash.gd")
const Kunst := preload("res://scripts/bike/kunst.gd")
const Heck := preload("res://scripts/bike/heck.gd")
const Fahrzeug := preload("res://scripts/bike/fahrzeug.gd")
const Waerme := preload("res://scripts/bike/waerme.gd")
const Lenkung := preload("res://scripts/bike/lenkung.gd")
const Blick := preload("res://scripts/bike/strassenblick.gd")

const TEIL_HZ := 480.0                           ## Teilschritte je Sekunde (Federung, Reifen, Motor)
const G := 9.81
const MASK := 1 | 2 | 4 | 8                      ## Ebenen Boden, Statisch, Lose Teile, Fahrzeuge
const KURVE_SCHNELL := 0.80      ## ueber 90 km/h nur noch dieser Anteil der Querbeschleunigung
const DREH_MAX := 1.65
const TK_AN := Vector2(0.60, 0.45); const TK_GAS := Vector2(0.45, 0.70)      ## sehr starkes Moped, in Fahrt NEU Gas gegeben (x = freie Strasse, y = gleich kommt eine Einmuendung oder Ecke): Anteil sofort / s fuer 0 bis 1. So kann man sie in der Stadt dosieren. Aus dem Stand, im Wheelie und solange W gedrueckt bleibt, aendert sich nichts
const TK_T := Vector2(0.25, 0.60)                  ## s: so lange braucht die E Ride nach einer richtigen Ecke, bis wieder die ganze Kraft da ist, sobald sie laengs zur Strasse steht / solange sie noch mitten in der Ecke oder auf der Kreuzung ist
const TK_ECKE := Vector2(0.28, 0.60); const TK_MERKT := 1.2      ## rad: erst wenn sie sich gerade so weit gedreht hat, war es eine Ecke (ganz ab dem zweiten Wert). In einer Ecke oder auf einer Kreuzung im Ort zaehlt langsames Lenken immer. Eine kurze Korrektur auf der Geraden nimmt danach keine Kraft weg / s, so lange zaehlt das Drehen
const KURVE_ENG := 2.0                           ## dasselbe in einer engen Ecke im Ort fuer E Ride und Jetforce: die ziehen ohne Gaenge immer durch und waeren mitten in der Ecke schon 5 bis 8 km/h zu schnell (27.12. gemessen, die S51 bleibt dort von selbst bei 20)
const KURVE_ZUG := 2.6                           ## so stark (m/s2) zieht das Gas in voller Schraeglage hoechstens (nicht bei "Echt")
const EINRAD_AY := 2.9
const EINRAD_DREH := 0.62
const EINRAD_W := 5.0
const QUER := 2.6
const ENGER := 1.15
const AUFRICHT := 0.16
const S_LANGSAM := 0.25                          ## im Schritttempo so viel flotter
const HECK := 0.16
const KURS_K := 5.0
const LEICHT := 40.0                 ## bis zu dieser Masse (kg) ist loses Zeug kein Hindernis
const FUEHR := 80.0
const ZEIGT := 0.30                              ## rad: so weit schlaegt der Lenker im Bild zusaetzlich ein, solange man lenkt (bis 25 km/h ganz, bei Tempo ein Drittel). Echt waeren es bei 40 km/h nur 6 bis 10 Grad, das sah aus, als drehte sich das ganze Moped statt der Lenker (27.12.). Rechnet nirgends mit
const ROLLT := Vector2(0.28, 1.0)      ## m/s: darunter steht sie, da bewegt Lenken nur den Lenker (1 km/h), ab dem zweiten Wert faehrt sie ihren kleinsten Kreis
const BO_AB := 0.7            ## Burnout: unter diesem Tempo (m/s) geht er los, ueber BO_BIS ist er vorbei
const BO_BIS := 3.0
const BO_HAFT := 0.55         ## so viel Halt hat das Hinterrad dabei noch: weniger = auch schwache Mopeds drehen durch
const BO_NACH := 1.3          ## s
const BO_DREH := 0.95         ## rad/s: so langsam schwenkt das Heck mit A/D im Kreis
const KANTE_NICK := 1.2       ## Bordstein: schneller (rad/s) nickt das Moped dabei nicht
const WAND_T := 0.75          ## so lange (s) nach einer gestreiften Wand gilt: ruhig aufrichten, kein Schwung dazu
const WAND_ROLL := 3.0        ## und so schnell (rad/s) richtet es sich dabei hoechstens auf
const WH_AUF := 2.5
const WH_AUF_TIEF := 3.8
const WH_LAST := 1.7
const WH_LAST_R := 0.8
const WH_AB := 1.1
const WH_NAH := 0.14
const WH_FERN := 0.50
const WH_D := 1.7
const WH_D_NAH := 4.3
const WH_D_AB := 1.6
const WH_UNRUHE := 0.85
const WH_NERVOES := 0.20
const WH_BREMS := 7.0
const WH_LEER := 2.4
const WH_BREMS_T := 0.35
const WH_GAS_T := 0.2
const WH_TIEF := [1.5, 0.9, 2.0]                 ## hinter dem Kipppunkt zieht es hoechstens so stark (rad/s²) nach hinten: der Fahrer haengt sich nach vorn. Normal, Leicht, Echt
const WH_GAS_TIEF := 3.4                         ## und so viel legt Vollgas dort drauf: Wer durchzieht, knallt aufs Heck
const SC_K := 9.0                                ## Heck auf dem Asphalt: so zuegig (1/s) nimmt sie dort die gewuenschte Drehung an (mit S SC_K_S). Klein = weich, knallt sie auf, federt sie sichtbar weiter
const SC_K_S := 14.0
const SC_REIB := 0.15                            ## so viel vom Gewicht (mal G) bremst das kratzende Heck auf Asphalt
const SC_QUER := [0.46, 9.0, 0.30]               ## rad Schraeglage im Kratzen: mehr geht nicht lange gut. Normal, Leicht (nie), Echt
const SC_LUFT := 0.55                            ## s: hebt sie im Kratzen kurz ab (Bordstein, Kante), bleibt es so lange ein Wheelie, statt als Sprung zu enden und als Landung hochkant zu zaehlen
const UE_KIPPT := [0.70, 0.50, 1.05]              ## rad/s: schneller kippt sie hinter dem Kipppunkt nicht nach hinten (Normal, Leicht, Echt), UE_BREMS = so fest haelt er dagegen (1/s)
const UE_BREMS := 20.0
const UE_WEG := [118.0, 106.0, 109.0]            ## Grad: erst hier faellt man nach hinten. Leicht bleibt dort haengen und faellt nie
const UE_SCHWER := 5.0                           ## Grad weniger bei schweren Mopeds
const UE_STEIGT := [0.12, 0.20]                  ## rad/s mit Vollgas ueber das Heck: fest, dazu je rad bis zur Grenze. Langsam genug, dass man es kommen sieht
const UE_ART := [1.0, 0.8, 1.5]
const UE_SINKT := 0.55                           ## rad/s, so sinkt sie ohne Gas aufs Heck zurueck
const UE_HOLT := 1.3                             ## rad/s je rad hinter dem Kipppunkt: so holt S sie zurueck, weit hinten zuegig, vorn ruhig
const WH_LUFT := 0.16
const WHIP_AB := Vector2(0.75, 1.60)             ## s Flugzeit: darunter legt Lenken sie nur ein wenig schraeg, darueber geht der ganze Whip
const WHIP_KLEIN := 0.09; const WHIP_GROSS := 0.66; const WHIP_TEMPO := 0.62; const WHIP_HEIM := 0.28
const WH_SCHUB := 520.0                          ## so viel Zug (N) kommt im Wheelie hoechstens auf die Strasse: man balanciert, statt nur schneller zu werden
const TRAEGT := 0.42                             ## so viel Kraft (kraft) braucht ein Gang, damit das Vorderrad oben bleiben kann. Danach waehlt die Automatik vor
const POPP_T := 0.5
const TIPP_T := 0.22
const SCHN_LANG := 0.60
const SCHN_KURZ := 0.10
const SCHN_LUFT := 0.35
const SCHN_FOLGE: Array[float] = [1.0, 0.45, 0.20]
const SCHN_RUHE := 1.0
const SCHN_HEISS := 0.30
const WM_DREHT := 0.92
const WM_ZIEH := 0.55
const WM_PAUSE := 0.40
const WM_LOHNT := 0.14
const WM_GUT := 0.50
const FANG_AB := 0.21
const FANG_K := 20.0
const FANG_W := 0.6
const FANG_D := 6.5
const FANG_V := 6.5
const ST_V := 5.0
const ST_HOCH := 1.8                             ## rad/s: so schnell hebt Umschalt + S das Heck, solange es tief ist ...
const ST_OBEN := 0.50                            ## ... und so langsam rund um den Kipppunkt
const ST_SINKT := 0.26                           ## losgelassen sinkt es am Kipppunkt nur so langsam (rad/s), weiter unten schneller
const ST_AB := 1.7                               ## mit W kommt es so schnell herunter
const ST_ZONE := 0.25                            ## rad um den Kipppunkt, in denen es schwebt
const ST_WEG := [0.44, 9.0, 0.30]                ## rad ueber den Kipppunkt: dann geht es ueber den Lenker. Normal, Leicht (nie), Echt
const ST_K := 9.0                                ## 1/s: so weich folgt das Heck
const ST_A := [6.0, 3.0, 1.3]                    ## Bremsen (m/s²): beim Hochholen, oben mit S, oben ohne S
const KOMBI_T := 0.16                            ## Pad: Gang hoch und runter innerhalb dieser Zeit (s) = Automatik an/aus
const LEHNEN_H := 0.15
const LEHNEN_V := 0.22
const SP_H := Vector2(0.52, 0.25)
const SP_TIPP := 0.36
const SP_KLEIN := 0.16
const SP_LADEN := 0.36
const SP_AB := 0.11
const SP_HALT := 0.8
const SP_PAUSE := 0.30
const SP_WEICH := 42.0
const SP_FANG := 20.0
const SP_RAMPE := 2.0
const FLIP_MOMENT := 460.0
const FLIP_RATE := 7.8
const KT := 135000.0
const CT := 420.0
const FELGE_AB := 0.020
const STUFE_G := 23.0                            ## m/s²: haerter stoesst ein Bordstein nie, das Rad rollt in ein paar Hundertsteln hinauf statt zu knallen
const FELGE_WEG := 0.90
const ANSCHLAG := 5200.0
const N_MAX := 14000.0                           ## so viel Aufstandskraft zaehlt hoechstens fuer die Haftung (N), an Kanten auch fuer den Stoss
const MU_RAD := 7.5                              ## ungefederte Masse je Rad (kg)
const KAPPA_P := 0.10
const ALPHA_Q := 0.155
const SIG_X := 0.12
const SIG_Y := 0.17
const RUTSCH := 0.80
const CAMBER := 0.80
const KLEMMT := 20.0
const GREIF := 0.9
const FEST := 16.0
const SCHIEB_V := 2.5
const ZIEHEN := 0.12
const FLATTERN := 2.2
const SPRUNG_ZEIT := 0.075                       ## so lange druecken die Huepf-Zylinder (s)
## Untergrund: [Haftung trocken, Haftung nass, Rollwiderstand, Rauheit m, Wellenlaenge m, 1 = Gelaende]
const BODEN := {
	asphalt = [1.0, 0.74, 0.018, 0.0004, 0.9, 0], concrete = [0.98, 0.72, 0.018, 0.0004, 1.1, 0], cobble = [0.86, 0.54, 0.024, 0.0026, 0.23, 0],
	metal = [0.62, 0.30, 0.018, 0.0008, 0.3, 0], gravel = [0.66, 0.60, 0.045, 0.0040, 0.31, 1], dirt = [0.74, 0.52, 0.042, 0.0055, 0.62, 1],
	grass = [0.66, 0.42, 0.060, 0.0070, 0.75, 1], forest = [0.62, 0.46, 0.065, 0.0100, 0.66, 1],
}
const ANG := [16.0, 30.0, 42.0, 53.0, 64.0, 76.0, 88.0, -22.0, -48.0]

class Wheel:
	var front := false
	var R := 0.29; var rc := 0.035
	var hub := Vector3.ZERO                      ## lokal, bei s = 0 (ausgefedert)
	var ax := Vector3.UP                         ## lokale Federachse (einfedern = Rad nach oben)
	var trav := 0.13; var k := 8000.0; var pre := 250.0; var reb := 600.0; var comp := 300.0; var prog := 0.5
	var J := 0.26
	var s := 0.0; var sd := 0.0; var w := 0.0; var angle := 0.0
	var s0 := 0.03; var heb := 0.0               ## heb: so viel (m) haelt das Heck das Rad vom Boden weg (heck.gd)
	var tb := 0.0                                ## Bremsmoment
	var contact := false; var cp := Vector3.ZERO; var cn := Vector3.UP; var pen := 0.0
	var hit := false; var p0 := Vector3.ZERO; var n0 := Vector3.UP; var steil := 0.0      ## steil: wie weit die Kante unter dem Rad schon geht (m), siehe _probe
	var ob := 0; var p1 := Vector3.ZERO; var n1 := Vector3.UP
	var N := 0.0; var Nf := 600.0; var Fx := 0.0; var Fy := 0.0; var ux := 0.0; var uy := 0.0
	var vl := 0.0; var vs := 0.0; var slip := 0.0
	var surf := "asphalt"; var mu := 1.0; var quer := 1.0; var crr := 0.018; var rough := 0.0; var wave := 6.0; var aid := 1.0; var qaid := 1.0; var stufe := false; var stufe_t := 0.0      ## stufe = Bordstein: kleine Kante auf ebenem Boden
	var eiert := 0.0                             ## Hoehenschlag in m (Plattfuss, krumme Felge)
	var vel := Vector3.ZERO                      ## Geschwindigkeit des Aufstandspunkts
	var gv := Vector3.ZERO                       ## Geschwindigkeit des Untergrunds (fahrende Autos)
	var kt := KT; var haft := 1.0; var haft_off := 1.0; var roll := 1.0      ## aus dem Reifendruck
	var nah := 0                                 ## > 0: Hindernis in Reichweite (Kante, Rampe, Wand), so viele Takte noch den Faecher rechnen
	var boden_id := 0; var boden_t := 0.0        ## welcher Koerper zuletzt gefragt wurde, wann wieder
	var rb: RigidBody3D; var rbf := 1.0; var rbf0 := 1.0; var jr := Vector3.ZERO      ## loses Teil vor dem Rad: bekommt den Gegenstoss

var st := BikeState.new()
var remote := false
var cfg := {}
var p := {}                                      ## Fahrzeugwerte aus dem Katalog
var lenk_mal := 1.0                     ## Admin "Verkehrt" (fx/admin_spieler.gd) setzt -1: links und rechts sind vertauscht. Sonst immer 1
var tank: Tank = null                   ## alle ausser der E Ride: Benzin, Reserve, leer (tank.gd)
var strom: Strom = null                 ## nur E Ride: Akku, Fahrstufe, Verbrauch (strom.gd)
var motor := Motor.new()
var crash := Crash.new()
var visual: Node3D; var rider: Node3D; var audio: Node3D; var fx: Node3D
var verschleiss: Node3D                          ## Pannen und Verschleiss, nur am eigenen Moped (nie bei remote)
var drive := {}                                  ## Fernsteuerung (Tests, Vorfuehrung): {gas, bremse, vorn, lenk, hinten, kupplung, hand, nitro}
var input_enabled := true
var zufuss: Node3D = null                        ## zufuss.gd, nur am eigenen Moped
var abgestiegen := false                         ## der Fahrer ist zu Fuss: Tasten gelten nicht dem Moped
var geparkt := false                             ## steht oder liegt fest an seinem Platz
var nitro_fill := 1.0                            ## 0..1 Vorrat Nitro/Rakete/Kerosin/Druckluft (Anzeige)
var boost := 0.0; var abblasen := 0.0; var duese := 0.0; var sprung := 0.0; var flamme := 0.0; var klemmer := 0.0; var _klemm_t := 0.0; var _klemm_s := 1.0
var spruenge := 0                                ## gezuendete Huepfer (Tests, Statistik)
var huepfer := false                             ## gerade in der Luft, weil der Fahrer selbst gesprungen ist (Taste springen)
var sprung_seit := 9.0                           ## s seit dem letzten eigenen Absprung. crash.gd: so ein Sprung bringt weder Punkte noch Schaden
var _sp := 0; var _sp_t := 0.0; var _sp_an := false; var _sp_alt := true; var _sp_sperr := true; var _sp_puffer := 0.0; var _sp_pause := 0.0; var _sp_v := 0.0; var _sp_n := Vector3.UP; var _sp_nick := 0.0; var _sp_phi := 0.0; var _sp_steht := false; var _sp_weich := 0.0; var _sp_h := 0.0; var _sp_weg := 0.0; var _sp_steigt := 0.0      ## siehe _springen()
var wf := Wheel.new(); var wr := Wheel.new()
var M := 153.5
var com := Vector3(0, 0.7, 0.08)                 ## aktueller Schwerpunkt (lokal), wandert mit dem Fahrer
var com0 := Vector3.ZERO
var I := Vector3(30, 17, 15)
var wet := 0.0
var assist := 0.6
var gas_hebt := true                             ## Einstellung wheelie_gas: sehr starke Mopeds (Motor.GAS_ALLEIN) kommen im ersten Gang auch ohne Kupplung hoch. false = nie. Gilt nicht fuer die E Ride: die steigt bei Vollgas immer von selbst
var ground_n := Vector3.UP
var kraft := 0.0                                 ## Motor.hebt() im eingelegten Gang: ab 1 hebt das Vorderrad allein mit Gas
var kunst := Kunst.new()                         ## laufende Meter und Sekunden fuer die Anzeige (kunst.gd)
var heck := Heck.new()                           ## womit und bei welchem Winkel das Heck aufsetzt (heck.gd)
var scrape := false                              ## das Heck kratzt gerade ueber den Boden
var sto_bal := 0.0                               ## Winkel bis zum Kipppunkt im Stoppie (rad), + = noch nicht erreicht
var pitch_bal := 0.0                             ## Winkel bis zum Kipppunkt im Wheelie (rad), + = noch nicht erreicht
var safe_pos := Vector3.ZERO; var safe_yaw := 0.0

var _B := Basis(); var _x := Vector3.ZERO; var _v := Vector3.ZERO; var _w := Vector3.ZERO
var _dv := Vector3.ZERO; var _dw := Vector3.ZERO; var _v_set := Vector3.ZERO; var _w_set := Vector3.ZERO
var _F := Vector3.ZERO; var _T := Vector3.ZERO
var _steer := 0.0; var _steer_t := 0.0; var _axf := Vector3.RIGHT
var _phi_t := 0.0; var _phi_td := 0.0; var _rz := 0.0; var _rz_alt := 0.0; var _fuehrt := 0.0; var _rutsch := 0.0      ## Sollwerte Schraeglage und Gierrate (+ = rechts), _fuehrt 0..1 = wie fest sie gelten
var _kurs := 0.0; var _kopf := 0.0; var _frei_t := 0.0; var _kurs_ok := false; var _drift := 0.0; var _einr := 0.0; var _pd_alt := 0.0; var _fuss := 0.55; var _nf_g := 700.0; var _nr_g := 800.0                       ## gehaltene Fahrtrichtung (rad, + = rechts herum)
var _th_voll := 0.9; var _mug := 1.12; var _eng := 0.0; var _phi_art := 0; var _qh := 1.0; var _bk := 0.0      ## Lenken: Neigung bei voller Taste (rad), Haftung geglaettet, enger durch Bremse, Rest vom Uebergang, Seitenhalt hinten (Drift), Bremskraft geglaettet
var _schn := 0; var _schn_t := 9.0; var _schn_vorn := true; var _heiss_k := 0.0; var _greif := 1.0      ## Schnalzer hintereinander, s seit dem letzten, Vorderrad war seitdem unten, Waerme der Kupplung, wie weit sie nach dem Loslassen wieder zieht
var antippen := false                            ## Umschalt antippen = Wheelie-Modus (E Ride, Roller, oder Einstellung wheelie_selbst). Sonst ist Umschalt beim Benziner nur die Kupplung
var wh_modus := false                            ## Wheelie-Modus an (Umschalt antippen), Anzeige im HUD
var _tipp_t := 0.0; var _tipp_ok := false; var _wm_zieh := -1.0; var _wm_pause := 0.0; var _wm_leer := 0.0; var _wm_gas := 1.0; var _wm_serie := false; var _wm_t := 0.0; var _wm_hoch := 0.0      ## Umschalt antippen, Kupplung im Wheelie-Modus: siehe _modus(), _selbst_kuppeln()
var _wh := 0; var _wh_t := 0.0; var _wgas := 0.0; var _wbr := 0.0; var _popp := 0.0; var _popp_t := 0.0; var _ein_s := 0.0; var _ein_d := 0.0; var _ein_v := 0.0; var _wh_auf := 0.0; var _modus_alt := false; var _wh_s := 0.0; var _wh_kup := false; var _vorn_t := 0.0; var _unruhe := 0.0      ## Wheelie, siehe _wheelie()
var _sc_voll := 0.0; var _sc_quer := 0.0; var _sc_ab := 0.0; var _sc_v := 0.0; var _sc_s := false; var _sc_t := 0.0; var _sc_aus := 9.0; var _heb_v := 0.0; var _burn := 0.0; var _bo_an := false; var _bo_t := 0.0; var _bo_leer := 0.0; var _bo_zeit := 0.0; var _bo_ruck := false; var _bo_kup := false; var _bo_dreh := 0.0      ## Scrape, siehe _kratzen()
var _sto := false; var _sto_t := 0.0; var _sto_zu := false      ## Stoppie, siehe _stoppie()
var _L2 := 0.605; var _ab_v := 0.0; var _ab_h := 0.0; var _env_t := 0.0; var _grund: Object = null
var _p_lenk := 0.0; var _p_sf := 0.0; var _p_sr := 0.0; var _p_wf := 0.0; var _p_wr := 0.0; var _n_lenk := 0.0; var _zeig := 0.0; var _n_wf := 0.0; var _n_wr := 0.0      ## voriger/jetziger Takt, fuer weiche Bilder zwischen den Takten
var _steh := 0.0; var _in_steer := 0.0; var _gas := 0.0; var _brake := 0.0; var _fbrake := 0.0; var _lean_z := 0.0; var _held := false
var _clutch := 0.0; var _hand := 0.0; var _nitro := false; var _nitro_f := 0.0
var _front_t := 0.0; var _rear_t := 0.0; var _air_t := 0.0; var _up_t := 0.0; var _stand := 0.0
var _q := PhysicsRayQueryParameters3D.new(); var _lose := {}      ## leichte Teile vor den Raedern: {Koerper: [Abstand beim ersten Beruehren, Sekunden]}
var _space: PhysicsDirectSpaceState3D
var _ready_ok := false
var _tele := false; var _tele_x := Transform3D()
var _air_ref := 0.0; var _land_n := Vector3.UP; var _land_t := 9.0; var _land_k := 0.0
var _crank := 0.0; var _tick := 0; var _hist := []; var _rng := RandomNumberGenerator.new()
var _cos := PackedFloat32Array(); var _sin := PackedFloat32Array()
var _shapes := []; var _rumble := 0.0; var _whip := 0.0; var _whip_v := 0.0; var _whip_x := Vector3.ZERO; var _air_ago := 9.0
var _heiss := 0.6; var _heiss_t := 0.0; var _gewarnt := 0; var _pannen := true; var _nitro_alt := false; var _hop := 0.0; var _hop_dreh := 0.0
var _flam_t := 0.0; var _flam_n := 0.0; var _gas_alt := 0.0; var _schalt_alt := false; var _frng := RandomNumberGenerator.new()
var _wart := ""; var _lern_t := 0.0; var _lern_pause := 0.0; var _kann := ""; var _kick_t := 0.0; var _modus_t := 9.0; var _modus_d := 0; var _modus_g := 1; var _still_t := 0.0
var _kante_t := 9.0; var _kz_v := 0.0; var _kz_b := 0.0; var _kz_auf := 0.0; var _kz_ls := 0.0; var _kz_w := 0.0; var _druck := 0.0; var _setzt := 0.0; var _setzt_w := false; var _pendel := true; var _wh_steht := 0.0; var _modus_pad := false; var _hops := false; var _hopser := 0; var _kratz_t := 0.0; var _auto_t := 0.0; static var _auto_gesagt := false; var _leer_t := 0.0; var _leer_pause := 0.0
var _wand_t := 9.0; var _flott := 1.0; var _flink := 1.0           ## Eigenart des Mopeds: wie schnell es sich hinlegt (1 = S51)
var lenk := Lenkung.new(); var blick := Blick.new()      ## Lenkung (lenkung.gd) und Blick auf die Strasse. Einstellung "Lenkung" waehlt lenk.art, gilt nur fuer den eigenen Spieler (auch in der Runde)
var _fak := {}; var _f_gas := 1.0; var _f_hebel := 1.0; var _fb_v := 1.0; var _fb_h := 1.0; var _f_nass := 1.0; var _f_zieht := 0.0; var _f_schraeg := 0.0; var _liegt := false; var _heiss0 := 0.6      ## siehe faktoren()
var _net_t := Transform3D(); var _net_v := Vector3.ZERO

# --- Aufbau ----------------------------------------------------------------------------------------------------------
func _init() -> void:
	custom_integrator = true; can_sleep = false; contact_monitor = true; max_contacts_reported = 6; continuous_cd = true
	collision_layer = 16; collision_mask = MASK; center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	var m := PhysicsMaterial.new(); m.friction = 0.18; m.bounce = 0.0; physics_material_override = m
	wf.front = true; _q.hit_from_inside = false; _q.collision_mask = MASK
	for a in ANG: _cos.append(cos(deg_to_rad(a))); _sin.append(sin(deg_to_rad(a)))

func _ready() -> void:
	_q.exclude = [get_rid()]
	var ev := get_node_or_null("/root/Events")
	if ev: ev.bike_config_changed.connect(_neu_eingestellt)

## Anderes Fahrzeug, Teil oder Farbe. Vom Moped ins Auto (oder zurueck) wechselt das ganze Skript (fahrzeug.gd)
func _neu_eingestellt() -> void:
	if remote or not is_same(_game("player"), self): return
	var c: Dictionary = get_node("/root/Game").config(); if Fahrzeug.passt(self, str(c.get("bike", "s51"))): setup(c)
	else: Fahrzeug.tausche(self)

func _game(k: String) -> Variant:
	var g := get_node_or_null("/root/Game"); return g.get(k) if g else null
## Spielregeln kommen immer aus Game.regel(): allein die eigenen, in einer Runde die des Gastgebers
func _regel(k: String) -> Variant: return get_node("/root/Game").regel(k)

var waerme := Waerme.new()                       ## echte Temperaturen in Grad C (waerme.gd), auch Regler, Akku und Bremsen
var hitze: float:                                ## daraus gerechnet: 0,3 kalt, 0,6 normal, 0,9 heiss, 1,0 klemmt
	get: return waerme.anteil
	set(x): waerme.anteil = x

func setup(c: Dictionary) -> void:
	var new_bike: bool = cfg.get("bike", "") != c.get("bike", "s51") or visual == null
	cfg = c.duplicate(true); p = Motor.params(cfg); var strom_an: bool = p.antrieb == "elektro"
	var riemen: bool = p.antrieb == "vario"; if strom_an != motor.elektro or riemen != motor.vario: motor = Elektro.new() if strom_an else Vario.new() if riemen else Motor.new()
	if p.antrieb == "viertakt" and float(Motor.klang(cfg).laut) >= 2.0: set_meta("laut", 1.6)                       # Ninja ohne Topf: die Streife hoert sie von weitem (life/police.gd lautstaerke)
	elif has_meta("laut"): remove_meta("laut")
	strom = (strom if strom else Strom.new()) if strom_an else null; motor.setup(cfg, p); st.elektro = strom_an; st.stufenlos = riemen; if strom: strom.setup(self)
	tank = null if strom_an or not Tank.hat(str(cfg.get("bike", "s51"))) else tank if tank else Tank.new(); st.tank = -1.0; st.reserve = false; if tank: tank.setup(self)
	var L: float = p.radstand; var rake := deg_to_rad(p.lenkkopf)
	wf.ax = Vector3(0, cos(rake), sin(rake)); wr.ax = Vector3(0, 0.985, 0.17).normalized()
	_setup_wheel(wf, p.rad_v, p.fw_v, p.k_v, p.vor_v, p.zug_v, p.druck_v, p.rad_traeg)
	_setup_wheel(wr, p.rad_h, p.fw_h, p.k_h, p.vor_h, p.zug_h, p.druck_h, float(p.rad_traeg) * 1.15)
	wr.rc = 0.037
	wf.kt = KT * float(p.reifen_k_v); wf.haft = p.haft_v; wf.haft_off = p.haft_off_v; wf.roll = p.roll_v
	wr.kt = KT * float(p.reifen_k_h); wr.haft = p.haft_h; wr.haft_off = p.haft_off_h; wr.roll = p.roll_h
	_heiss = Motor.heat(p); _heiss0 = _heiss; _heil(); duese = 0.0; boost = 0.0; flamme = 0.0; klemmer = 0.0; _heiss_t = 0.0; _gewarnt = 0; _hop = 0.0
	waerme.setup(str(cfg.get("bike", "s51")), p, motor.ps_peak)
	if new_bike: waerme.kalt()
	_mass_props(true)
	# statische Einfederung mit Fahrer -> Ursprung liegt im Stand genau auf dem Boden
	var m0 := M; var b := L * 0.5 - com0.z
	wf.s0 = _static_sag(wf, m0 * G * b / L); wr.s0 = _static_sag(wr, m0 * G * (L - b) / L)
	wf.hub = Vector3(0, wf.R, -L * 0.5) - wf.ax * wf.s0; wr.hub = Vector3(0, wr.R, L * 0.5) - wr.ax * wr.s0
	wf.s = wf.s0; wr.s = wr.s0
	_build_shapes(); st.rpm_max = p.n_max; _L2 = L * 0.5; _ab_v = p.ab_v; _ab_h = p.ab_h; wf.boden_id = 0; wr.boden_id = 0; _env_t = 0.0
	var s: Variant = _game("settings"); if s is Dictionary: assist = _regel("assist"); gas_hebt = strom != null or bool(s.get("wheelie_gas", true)); antippen = strom != null or motor.vario or bool(s.get("wheelie_selbst", false)); motor.auto = s.get("auto_shift", true); motor.echt = s.get("kupplung_echt", false); _pannen = _regel("pannen"); lenk.art = Lenkung.ARTEN.get(str(s.get("lenkung", "normal")), Lenkung.ARTEN.normal)
	motor.hilfe = assist > 0.15
	_attach(new_bike); _ready_ok = true; heck.neu(self); scrape = false
	if verschleiss: verschleiss.neu()

## VERSCHLEISS. verschleiss.gd ruft das nur, wenn sich etwas aendert (nicht je Takt). Schluessel: verschleiss.gd NEUTRAL; alles heil = auf den Millimeter das Verhalten ohne Verschleiss.
## Ohne Angabe gibt es nur die gerade geltenden Faktoren zurueck.
func faktoren(f := {}) -> Dictionary:
	if f.is_empty() or p.is_empty(): return _fak
	_fak = f
	for a: Array in [[wf, "v"], [wr, "h"]]:
		var wh: Wheel = a[0]; var s: String = a[1]; var g: float = f["grip_" + s]; var d: float = f["daempf_" + s]
		wh.haft = float(p["haft_" + s]) * g; wh.haft_off = float(p["haft_off_" + s]) * g; wh.roll = float(p["roll_" + s]) * float(f["roll_" + s]); wh.kt = KT * float(p["reifen_k_" + s]) * float(f["luft_" + s])
		wh.k = float(p["k_" + s]) * float(f["feder_" + s]); wh.reb = float(p["zug_" + s]) * d; wh.comp = float(p["druck_" + s]) * d; wh.eiert = f["rundlauf_" + s]
	motor.verschleiss(f); _heiss = _heiss0 + float(f.hitze)
	_f_gas = f.gas; _f_hebel = f.hebel; _fb_v = f.bremse_v; _fb_h = f.bremse_h; _f_nass = f.nass; _f_zieht = f.zieht; _f_schraeg = f.schraeg; _liegt = f.antrieb < 0.1 or f.an < 0.5 or f.gas < 0.5
	return _fak
func _heil() -> void: _fak = {}; _f_gas = 1.0; _f_hebel = 1.0; _fb_v = 1.0; _fb_h = 1.0; _f_nass = 1.0; _f_zieht = 0.0; _f_schraeg = 0.0; _liegt = false; wf.eiert = 0.0; wr.eiert = 0.0

func _setup_wheel(wh: Wheel, r: float, tr: float, k: float, pre: float, reb: float, comp: float, j: float) -> void:
	wh.R = r; wh.trav = tr; wh.k = k; wh.pre = pre; wh.reb = reb; wh.comp = comp; wh.J = j; wh.prog = p.prog

func _static_sag(wh: Wheel, load_n: float) -> float:
	var a := 0.0; var b := wh.trav
	for i in 24:
		var m := (a + b) * 0.5
		if _spring(wh, m) * wh.ax.y > load_n * wh.ax.y * wh.ax.y: b = m
		else: a = m
	return (a + b) * 0.5

func _spring(wh: Wheel, s: float) -> float:
	var x := s / wh.trav; var f := wh.pre + wh.k * s * (1.0 + wh.prog * x * x)
	if x > 0.86: var e := (x - 0.86) * wh.trav; f += 90000.0 * e + 2.2e6 * e * e
	return f

## Masse, Schwerpunkt und Traegheit aus Moped + Fahrer
func _mass_props(with_rider: bool) -> void:
	var L2: float = float(p.radstand) * 0.5; var mb: float = p.masse; var mr := 75.0 if with_rider else 0.0
	M = mb + mr
	var cb := Vector3(0, p.sp_hoehe, L2 - float(p.sp_hinten)); var cr := Vector3(0, p.fahrer_hoehe, L2 - float(p.fahrer_hinten))
	com0 = (cb * mb + cr * mr) / M; com = com0
	I = Vector3(p.i_nick, p.i_gier, p.i_roll) * (1.0 if with_rider else 0.55)
	if with_rider and _soz > 0.0: _soz_dazu()
	mass = M; center_of_mass = com0; inertia = I
	_flink = clampf(1.0 + 0.8 * (float(p.wendig) - 1.0), 0.90, 1.12); lenk.rege = smoothstep(2.2, 3.0, (float(p.bremse_v) + float(p.bremse_h)) / maxf(M, 60.0))

## HINTEN SITZT JEMAND (net/sozius.gd): kg und Sitzpunkt. Gewicht, Schwerpunkt und Traegheit wandern in einer halben Sekunde hinueber, damit nichts springt. Ohne Mitfahrer rechnet alles genau wie vorher
var sozius_ziel := 0.0; var _soz := 0.0; var _soz_p := Vector3(0, .8, .6)
func sozius(kg: float, sitz: Vector3) -> void:
	sozius_ziel = kg; if kg > 0.0: _soz_p = sitz
	sleeping = false
func _soz_dazu() -> void:
	var c := _soz_p + Vector3(0, .28, -.05); var d := c - com0; var red := M * _soz / (M + _soz); com0 = (com0 * M + c * _soz) / (M + _soz); com = com0; M += _soz
	I += Vector3(d.y * d.y + d.z * d.z, d.z * d.z, d.y * d.y) * red + Vector3(6.0, 2.0, 5.0) * (_soz / 65.0)
func _soz_takt(dt: float) -> void:
	if st.crashed: _soz = 0.0; return          # crash.gd rechnet ohne Fahrer und ohne Mitfahrer
	_soz = move_toward(_soz, sozius_ziel, 130.0 * dt); _mass_props(true); if _shapes.size() > 6: (_shapes[6] as CollisionShape3D).disabled = _soz < 40.0

func _build_shapes() -> void:
	for s in _shapes: s.queue_free()
	_shapes.clear(); var L2: float = float(p.radstand) * 0.5
	var add := func(sh: Shape3D, pos: Vector3, rot := Vector3.ZERO) -> CollisionShape3D:
		var c := CollisionShape3D.new(); c.shape = sh; c.position = pos; c.rotation = rot; add_child(c); _shapes.append(c); return c
	var box := BoxShape3D.new(); box.size = Vector3(0.18, 0.26, 0.50); add.call(box, Vector3(0, 0.43, 0.02))                       # 0 Motor/Rahmen (setzt bei 50 Grad Schraeglage nicht auf)
	var sf := SphereShape3D.new(); sf.radius = 0.14; add.call(sf, Vector3(0, float(p.rad_v) + 0.12, -L2 + 0.01))                   # 1 Vorderrad
	var sr := SphereShape3D.new(); sr.radius = 0.14; add.call(sr, Vector3(0, float(p.rad_h) + 0.09, L2 - 0.02))                    # 2 Hinterrad
	var bar := CapsuleShape3D.new(); bar.radius = 0.05; bar.height = 0.68; add.call(bar, Vector3(0, 0.95, -0.28), Vector3(0, 0, PI * 0.5)) # 3 Lenker
	var top := CapsuleShape3D.new(); top.radius = 0.13; top.height = 0.72; add.call(top, Vector3(0, 0.74, 0.30), Vector3(PI * 0.5, 0, 0)) # 4 Tank/Sitz/Heck
	var body := CapsuleShape3D.new(); body.radius = 0.19; body.height = 0.86; add.call(body, Vector3(0, 1.24, 0.14), Vector3(-0.12, 0, 0)) # 5 Fahrer
	crash.rider_shape = 5
	var hinten := CapsuleShape3D.new(); hinten.radius = 0.19; hinten.height = 0.80; (add.call(hinten, Vector3(0, 1.20, 0.60), Vector3(-0.12, 0, 0)) as CollisionShape3D).disabled = _soz < 40.0          # 6 Mitfahrer, nur wenn einer da ist

func _attach(new_bike: bool) -> void:
	var id: String = cfg.get("bike", "s51")
	var mk := func(path: String) -> Node3D:
		if not ResourceLoader.exists(path): return null
		var s: Variant = load(path)
		if not (s is GDScript and (s as GDScript).can_instantiate()): return null
		var n: Variant = s.new(); if not n is Node3D: return null
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(n); return n
	if visual == null: visual = mk.call("res://scripts/bike/bike_visual.gd")
	if visual and visual.has_method("setup"): visual.setup(id, cfg)
	if visual: _place_visual()
	if rider == null and not get_meta("no_rider", false): rider = mk.call("res://scripts/bike/rider.gd")
	if rider and rider.has_method("setup") and new_bike: rider.setup("fahrer", visual)
	if audio == null and DisplayServer.get_name() != "headless": audio = mk.call("res://scripts/audio/engine_audio.gd")
	if audio and audio.has_method("setup"): audio.setup(id, cfg)
	if fx == null and DisplayServer.get_name() != "headless": fx = mk.call("res://scripts/fx/bike_fx.gd")
	if fx and fx.has_method("setup"): fx.setup(id, cfg)
	if verschleiss == null and not remote: verschleiss = mk.call("res://scripts/bike/verschleiss.gd")

## Das Modell steht ausgefedert mit beiden Reifen auf y = 0. Mit Fahrer sackt der Rahmen um s0 ein.
func _place_visual() -> void:
	var L: float = p.radstand
	var yf := -wf.s0 * wf.ax.y; var yr := -wr.s0 * wr.ax.y
	visual.transform = Transform3D(Basis(Vector3.RIGHT, atan2(yf - yr, L)), Vector3(0, (yf + yr) * 0.5, 0))

func set_input_enabled(b: bool) -> void: input_enabled = b

## Stoss: v = Geschwindigkeitsaenderung in m/s
func add_impulse(v: Vector3) -> void: _dv += v

## Aufrecht an eine Stelle setzen. pos = Boden, yaw = Drehung um Y (0 = nach -Z/Norden). Ein Sturz ist damit vorbei (Schnellreise, Rennstart im Netz)
func teleport(pos: Vector3, yaw: float) -> void:
	if zufuss: zufuss.versetzt()                                                 # Schnellreise, Mission, Werkstatt: wer das Moped versetzt, setzt den Fahrer wieder drauf
	var lag: bool = st.crashed and not remote; if lag: crash.aufstehen(self)
	var bas := Basis(Vector3.UP, yaw)
	if is_inside_tree() and _ready_ok:                                            # Laengsneigung dem Boden anpassen
		var sp := get_world_3d().direct_space_state; var L2 := float(p.radstand) * 0.5; var hy := []
		if sp:
			for z in [-L2, L2]:
				var o := pos + bas * Vector3(0, 0, z); _q.from = o + Vector3.UP * 1.5; _q.to = o - Vector3.UP * 1.5
				var r := sp.intersect_ray(_q); if not r.is_empty(): hy.append(r.position.y)
		if hy.size() == 2 and absf(hy[0] - hy[1]) < L2 * 1.4: pos.y = (hy[0] + hy[1]) * 0.5; bas = bas * Basis(Vector3.RIGHT, atan2(hy[0] - hy[1], L2 * 2.0))
	_tele_x = Transform3D(bas, pos + Vector3.UP * 0.01); _tele = true
	global_transform = _tele_x; linear_velocity = Vector3.ZERO; angular_velocity = Vector3.ZERO
	st.transform = _tele_x; st.velocity = Vector3.ZERO; st.speed = 0.0; _clear_motion()
	safe_pos = pos; safe_yaw = yaw; _hist.clear()
	if is_inside_tree(): reset_physics_interpolation()
	if lag: _emit("respawned")

func _clear_motion() -> void:
	_v = Vector3.ZERO; _w = Vector3.ZERO; _dv = Vector3.ZERO; _dw = Vector3.ZERO; _v_set = Vector3.ZERO; _w_set = Vector3.ZERO
	_steer = 0.0; _steer_t = 0.0; _zeig = 0.0; _phi_t = 0.0; _phi_td = 0.0; _rz = 0.0; _rz_alt = 0.0; _kurs_ok = false; _drift = 0.0; _rutsch = 0.0; _in_steer = 0.0; _druck = 0.0; lenk.neu(); blick.weg(); _eng = 0.0; _phi_art = 0; _qh = 1.0; _bk = 0.0
	_sp = 0; _sp_puffer = 0.0; _sp_weich = 0.0; _sp_sperr = true; huepfer = false; sprung_seit = 9.0; st.hocke = 0.0
	_schn = 0; _schn_t = 9.0; _heiss_k = 0.0; _greif = 1.0; motor.rutscht = 0.0
	_wand_t = 9.0; _kante_t = 9.0; _setzt = 0.0; _pendel = true; _kz_v = 0.0; _kz_b = 0.0; _kz_auf = 0.0; _kz_w = 0.0; _wh = 0; _wh_t = 0.0; _wgas = 0.0; _wbr = 0.0; _popp = 0.0; _popp_t = 0.0; _wh_auf = 0.0; _modus_alt = false; _wh_s = 0.0; _wh_kup = false; _vorn_t = 0.0; wh_modus = false; _wm_zieh = -1.0; _wm_pause = 0.0; _wm_leer = 0.0; _tipp_ok = false; _sto = false; _lean_z = 0.0; _air_t = 0.0; _up_t = 0.0; _whip = 0.0; _front_t = 0.0; _rear_t = 0.0
	_steh = 1.0; _einr = 0.0; _ein_s = 0.0; _ein_d = 0.0; _pd_alt = 0.0; _fuss = 0.55; _nf_g = 700.0; _nr_g = 800.0; _frei_t = 0.0; _kopf = 0.0; _kurs = 0.0; _fuehrt = 0.0; _held = false
	scrape = false; _sc_voll = 0.0; _sc_quer = 0.0; _sc_ab = 0.0; _sc_t = 0.0; _sc_aus = 9.0; _heb_v = 0.0; _burn = 0.0; _bo_an = false; _bo_t = 0.0; _bo_leer = 0.0
	_sto_t = 0.0; _sto_zu = false; _gas = 0.0; _brake = 0.0; _fbrake = 0.0; _clutch = 0.0; _hand = 0.0; _stand = 0.0; _air_ref = 0.0; _land_t = 9.0; _land_k = 0.0; _air_ago = 9.0; _gas_alt = 0.0
	for k in _lose.keys(): if is_instance_valid(k): remove_collision_exception_with(k)
	if not _lose.is_empty(): _lose.clear(); _q.exclude = [get_rid()]
	for wh: Wheel in [wf, wr]: wh.s = wh.s0; wh.sd = 0.0; wh.w = 0.0; wh.ux = 0.0; wh.uy = 0.0; wh.contact = false; wh.hit = false; wh.ob = 0; wh.N = 0.0; wh.cn = Vector3.UP; wh.nah = 0; wh.boden_id = 0; wh.heb = 0.0
	motor.ruhe(); motor.gear = 0 if motor.echt and not motor.auto and not motor.elektro and not motor.vario else 1; motor.running = true; _wart = ""; _kick_t = 0.0; motor.bremst = 0.0; motor.lader = 0.0
	klemmer = 0.0; _heiss_t = 0.0; _hop = 0.0; duese = 0.0; _flam_t = 0.0

func reset_upright() -> void: crash.recover(self)

func _emit(sig: String, args := []) -> void:
	var ev := get_node_or_null("/root/Events"); if ev and ev.has_signal(sig): ev.callv("emit_signal", [sig] + args)

# --- Eingaben ---------------------------------------------------------------------------------------------------------
func _controls(dt: float) -> void:
	var gas := 0.0; var br := 0.0; var vb := 0.0; var lr := 0.0; var gz := 0.0; var cl := 0.0; var hb := 0.0; var ni := false; var tr := ""; var horn := false; var sp := false
	if not drive.is_empty():
		sp = drive.get("sprung", false); _sp_sperr = false
		gas = drive.get("gas", 0.0); br = drive.get("bremse", 0.0); vb = drive.get("vorn", 0.0); lr = drive.get("lenk", 0.0); gz = drive.get("hinten", 0.0)
		cl = drive.get("kupplung", 0.0); hb = drive.get("hand", 0.0); ni = drive.get("nitro", false); tr = drive.get("trick", ""); horn = drive.get("hupe", false)
	elif input_enabled and not abgestiegen and not get_meta(&"foto", false) and InputMap.has_action(&"gas"):      # Fotomodus in der Runde (dort steht das Spiel nicht): die Tasten gehoeren der Kamera
		gas = Input.get_action_strength(&"gas"); br = Input.get_action_strength(&"bremse"); vb = Input.get_action_strength(&"vorderbremse")
		lr = (Input.get_action_strength(&"rechts") - Input.get_action_strength(&"links")) * lenk_mal; gz = Input.get_action_strength(&"gewicht_hinten") - Input.get_action_strength(&"gewicht_vorn")
		cl = Input.get_action_strength(&"kupplung"); hb = Input.get_action_strength(&"handbremse"); ni = Input.is_action_pressed(&"nitro"); horn = Input.is_action_pressed(&"hupe")
		sp = Input.is_action_pressed(&"springen")
		if sp and get_viewport().gui_get_focus_owner() != null: _sp_sperr = true      # Fragefenster oder Chat offen: die Leertaste gehoert dem Knopf oder dem Text
		if _sp_sperr: _sp_sperr = sp; sp = false                                  # die Taste ist noch vom Menue oder vom Aufsteigen gedrueckt: erst loslassen
		if Input.is_action_pressed(&"trick1"): tr = "superman"
		elif Input.is_action_pressed(&"trick2"): tr = "nohander"
		elif Input.is_action_pressed(&"trick3"): tr = "tabletop"
		if st.airborne and tr == "":                                             # nur Gamepad: in der Luft sind LB/B frei. Umschalt und Leertaste machen keine Tricks
			if cl > 0.5 and _vom_pad("kupplung"): tr = "superman"
			elif Input.is_action_pressed(&"springen") and not huepfer and _vom_pad("springen"): tr = "nohander"
		_modus_t += dt
		if Input.is_action_just_pressed(&"hoch"): _gangtaste(1)
		if Input.is_action_just_pressed(&"runter"): _gangtaste(-1)
		_kratz_hinweis(dt)
		if InputMap.has_action(&"schaltmodus") and Input.is_action_just_pressed(&"schaltmodus"): schaltmodus()
		if Input.is_action_just_pressed(&"licht"): st.headlight = not st.headlight
		if Input.is_action_just_pressed(&"reset") and _tick > 30: crash.recover(self); return
	else: _sp_sperr = true
	_sp_an = sp and not st.crashed
	if _f_hebel <= 0.0: cl = 0.0                                                 # Kupplungszug gerissen: der Hebel ist tot
	if st.crashed: gas = 0.0; br = 0.0; vb = 0.0; lr = 0.0; gz = 0.0; cl = 1.0; hb = 0.0; ni = false; tr = ""
	st.horn = horn; st.trick = tr if st.airborne or st.wheelie else ""
	# digitale Tasten weich machen, analoge Achsen kaum verzoegern
	var rauf := 9.0
	if gas > _gas and motor.elektro and lenk.stark > 0.0 and st.speed > 3.0 and not wh_modus and _wh != 1 and not st.airborne and assist > 0.2 and _hand < 0.1 and not _bo_an:
		var nah := 1.0 - smoothstep(1.2, 2.8, (blick.abzweig - 3.0) / st.speed); if _gas >= lerpf(TK_AN.x, TK_AN.y, nah): rauf = lerpf(9.0, 1.0 / lerpf(TK_GAS.x, TK_GAS.y, nah), lenk.stark)
	_gas = move_toward(_gas, gas, dt * (rauf if gas > _gas else 16.0))
	_brake = move_toward(_brake, br, dt * (13.0 if br > _brake else 16.0)); _fbrake = move_toward(_fbrake, vb, dt * (11.0 if vb > _fbrake else 16.0))
	_clutch = move_toward(_clutch, cl, dt * 22.0); _hand = move_toward(_hand, hb, dt * 9.0); _nitro = ni
	# Lenkbefehl = Wunsch nach Kurve (-1..1), siehe lenkung.gd. _druck waechst, solange die Taste gehalten wird; _in_steer = Anteil der engsten Kurve, die gerade geht
	var u := lr; var tv := absf(st.speed)
	if crash.wand_t < 0.35:                                                         # eben eine Wand gestreift: nicht wieder hineinlenken, leicht weg davon
		var weg := signf(_B.x.dot(crash.wand_n)); if u * weg < 0.3: u = weg * 0.3
	_flott = minf(_flink, lerpf(1.12, 1.0, lenk.stark)) * lerpf(1.0, 0.88, smoothstep(20.0, 29.0, tv)) * (1.6 if crash.wand_t < 0.35 else 1.0)
	lenk.taste(dt, u, _flott * (1.0 + S_LANGSAM * (1.0 - smoothstep(3.0, 7.0, tv))) * lerpf(1.0, 0.70, _einr)); _druck = lenk.druck; _in_steer = lenk.anteil
	lenk.stark = smoothstep(0.9, 1.3, kraft); blick.links = 0.35 * lenk.stark; lenk.eilig = maxf(1.0 if crash.wand_t < WAND_T or st.airborne else _einr, smoothstep(0.3, 0.8, _brake))
	# Gewicht: Koerper geht beim Wheelie und Stoppie von selbst mit, die Lehn-Tasten sind nur Zugabe
	_held = gz > 0.35
	var gt := gz
	if absf(gz) < 0.05:
		if motor.gezogen() and _gas > 0.5 and _brake < 0.5 and st.speed < 14.0 and wf.contact and wr.contact: gt = 0.55        # holt aus
		elif (_wh > 0 or wh_modus) and (_air_t < WH_LUFT or huepfer): gt = 0.45 if _wh != 2 else -0.2      # in der Luft nicht: Salto nur, wenn der Spieler sich selbst lehnt
		elif _sto: gt = -0.55
		elif _bo_an: gt = -0.6                                                       # Burnout: Gewicht nach vorn
	_lean_z = move_toward(_lean_z, gt, dt * 6.0)

func _surface(wh: Wheel, col: Object, pos: Vector3) -> void:
	var s := ""
	if col and col.has_meta("surface"): s = str(col.get_meta("surface"))
	if s == "" or not BODEN.has(s):
		s = "asphalt"
		if _grund != null and is_instance_valid(_grund): s = str(_grund.call(&"surface", pos.x, pos.z))
		if not BODEN.has(s): s = "asphalt"
	wh.surf = s; var d: Array = BODEN[s]
	var dry: float = p.grip; var off: float = p.grip_off
	var mu := lerpf(d[0], d[1], wet)
	mu *= off * 1.06 * wh.haft_off if d[5] == 1 else dry * wh.haft * lerpf(1.0, float(p.grip_nass) * _f_nass, wet)
	wh.quer = lerpf(1.5, QUER, smoothstep(0.0, 0.4, assist)) * pow(clampf(mu / 1.12, 0.25, 1.0), -0.2)      # seitlich halten die Reifen viel mehr als laengs (gewollt): Kurven rutschen nie zufaellig weg
	wh.mu = mu; wh.crr = d[2] * float(p.rollwid) * wh.roll * (pow(float(p.roll_v if wh.front else p.roll_h), -1.5) / clampf(off, 0.8, 1.5) if d[5] == 1 else 1.0);      # im Gelaende rollt ein weicher Reifen leichter (sinkt nicht ein)
	wh.rough = d[3]; wh.wave = TAU / float(d[4])

# --- Kernschleife -----------------------------------------------------------------------------------------------------
var messen := false; var mess_us := 0; var mess_n := 0                             ## Rechenzeit messen (dev/test_lenkung.gd)
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if remote or not _ready_ok or geparkt: return
	if not messen: _takt(state); return
	var t0 := Time.get_ticks_usec(); _takt(state); mess_us += Time.get_ticks_usec() - t0; mess_n += 1

func _takt(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step; var sub := maxi(3, roundi(dt * TEIL_HZ)); var h := dt / sub
	_space = state.get_space_state(); _tick += maxi(1, roundi(state.step * 120.0))                 # crash.gd zaehlt in 1/120 s
	if _tele:
		_tele = false; state.transform = _tele_x; state.linear_velocity = Vector3.ZERO; state.angular_velocity = Vector3.ZERO; _clear_motion()
	var xf := state.transform
	_B = xf.basis.orthonormalized(); _bild_vor()
	var vj := state.linear_velocity; var wj := state.angular_velocity
	if not (vj.is_finite() and wj.is_finite() and xf.origin.is_finite()) or xf.origin.y < -60.0:
		push_warning("Moped ausserhalb der Welt - zurueckgesetzt"); crash.recover(self); state.linear_velocity = Vector3.ZERO; state.angular_velocity = Vector3.ZERO; return
	var hitv := vj - _v_set                                                   # was Jolt durch Zusammenstoss geaendert hat
	vj += _dv; _w = wj + _dw
	var cj := _B * center_of_mass
	_env_t -= dt
	if _env_t <= 0.0: _env_t = 0.5; _env()
	if _soz != sozius_ziel: _soz_takt(dt)
	crash.contacts(self, state, hitv, dt)
	if hitv.length_squared() > 0.6: _kurs_ok = false                          # Rempler: der neue Kurs gilt
	if crash.prallt: crash.prallt = false; vj = crash.neu_v; _w = _w_set + _dw; _kurs_ok = false      # Wand gestreift: abprallen statt haengen bleiben
	_controls(dt)
	if _tele: return
	# Fahrer verschiebt den Schwerpunkt
	var fr := 75.0 / M if not st.crashed else 0.0
	var dz := _lean_z * (LEHNEN_H if _lean_z > 0.0 else LEHNEN_V)
	com = com0 + Vector3(-_phi_t * 0.05 * fr, -absf(_lean_z) * 0.05 * fr, dz * fr)
	var cw := _B * com
	_x = xf.origin + cw; _v = vj + _w.cross(cw - cj)
	_F = Vector3.ZERO; _T = Vector3.ZERO; _fuehrt = 0.0
	_assists(dt)
	if not _lose.is_empty(): _wegschieben(dt)
	var F0 := _F; var T0 := _T
	_axf = _B.x.rotated(_B * wf.ax, -_steer)
	var iinv := Vector3(1.0 / I.x, 1.0 / I.y, 1.0 / I.z); var im := 1.0 / M
	var ff := 1.0 - exp(-h * FUEHR); var fk := ff * _fuehrt; var fg := (1.0 - exp(-h * FUEHR * 2.0)) * _fuehrt; var halb := sub >> 1; var phi_z := _phi_t - _phi_td * dt; var dr := (_rz - _rz_alt) / sub; var rz := _rz_alt; _rz_alt = _rz
	var dreh := maxf((_x - wr.cp).dot(Vector3.UP.cross(_B.x).normalized()), 0.0) * _fuehrt if _phi_art == 0 and wr.contact and _up_t > 0.1 and absf(st.speed) > 0.8 else 0.0
	var vy0 := _v.y; var kante := false
	for i in sub:
		if i == 0 or i == halb and sub > 5:
			cw = _B * com
			_probe(wf, _x + _B * (wf.hub + wf.ax * wf.s) - cw, _axf, i == 0, dt)
			_probe(wr, _x + _B * (wr.hub + wr.ax * wr.s) - cw, _B.x, i == 0, dt)
		_F = F0; _T = T0
		_wheel(wf, _axf, h); _wheel(wr, _B.x, h); kante = kante or wf.stufe_t > 0.0 and wf.contact or wr.stufe_t > 0.0 and wr.contact
		_v += Vector3(_F.x * im, _F.y * im - G, _F.z * im) * h; _x += _v * h
		# Drehung: Euler-Gleichung mit Traegheit im Koerpersystem
		var wl := _w * _B                                                      # = B^T * w
		var tl := _T * _B
		wl += (tl - wl.cross(Vector3(I.x * wl.x, I.y * wl.y, I.z * wl.z))) * iinv * h
		_w = _B * wl
		phi_z += _phi_td * h; rz += dr
		if fk > 0.0:                                                           # Rollen und Gieren fuehren, Nicken bleibt frei
			var X := _B.x; var fl := Vector3(X.z, 0.0, -X.x); var ll := fl.length()
			if ll > 0.2:
				fl /= ll; var n := X.cross(fl); var pd := _phi_td + clampf((phi_z - asin(clampf(-X.y, -1.0, 1.0))) * 15.0, -1.5, 1.5)
				var w0 := _w.dot(fl); var roll := (pd - w0) * fk; _w += fl * roll + n * ((-rz * ll - _w.dot(n)) * fg)
				if wf.contact or wr.contact: _fuss += ((_x - (wr.cp if wr.contact else wf.cp)).dot(n) - _fuss) * 0.1
				if wf.contact or wr.contact or _front_t < 0.12 or _rear_t < 0.12:   # Das Moped legt sich um die Reifen, nicht um den Schwerpunkt (sonst schieben die Raeder zur falschen Seite und heben beim Aufrichten ab)
					var pf := lerpf(_pd_alt, pd, ff); _v += (fl.cross(n) * (pf - _pd_alt) - n * (pf * pf * h)) * (_fuss * _fuehrt); _pd_alt = pf      # gleich traege wie die Drehung selbst, sonst wischen die Raeder weg
				else: _pd_alt = w0
				if dreh > 0.0: _v += Vector3(X.x, 0.0, X.z) * (dr * dreh / ll)            # gedreht wird um das Hinterrad: es laeuft in der Spur nach, statt nach aussen zu wischen
		var an := _w.length()
		if an > 40.0: _w *= 40.0 / an; an = 40.0
		if an > 1e-7:
			var rot := Basis(_w / an, an * h); _B = rot * _B; _axf = rot * _axf
	_B = _B.orthonormalized()
	if kante and not st.crashed and _sp != 2: _v.y = minf(_v.y, maxf(vy0, 1.4 + 0.02 * absf(st.speed)))      # Bordstein: hochrollen, nicht abheben
	_kante_t = 0.0 if kante else _kante_t + dt
	if (_kante_t < 0.4 or _air_ago > 0.5 and absf(_phi_t) > 0.3) and not st.crashed and _wh != 1 and not _sto and assist > 0.15: _kante_ruhig()
	if crash.wand_t < WAND_T and not st.crashed: _wand_ruhe()
	if wf.rb: _gegenstoss(wf)
	if wr.rb: _gegenstoss(wr)
	# Ergebnis als Geschwindigkeit an Jolt geben (genau die Strecke der Teilschritte), Rest merken
	var org := _x - _B * com
	var xj0 := xf.origin + xf.basis * center_of_mass; var xj1 := org + _B * center_of_mass
	_v_set = (xj1 - xj0) / dt
	var b0 := xf.basis.orthonormalized()                                          # kleine Drehung genau: Summe der Achsen-Kreuzprodukte = 2 sin(a) * Achse
	var ax := (b0.x.cross(_B.x) + b0.y.cross(_B.y) + b0.z.cross(_B.z)) * 0.5; var sa := ax.length()
	_w_set = ax * ((asin(minf(sa, 1.0)) / sa if sa > 1e-6 else 1.0) / dt)
	_dv = _v + _w.cross(_B * (center_of_mass - com)) - _v_set; _dw = _w - _w_set
	state.linear_velocity = _v_set; state.angular_velocity = _w_set
	_write_state(dt, Transform3D(_B, org))
	var n := maxi(1, roundi(dt * 120.0))                                            # crash.gd zaehlt in 1/120 s (z. B. Aufprall = Tempoverlust in 6 Zaehlern)
	for k in n: crash.tick(self, dt / n)
	if crash.mine(self): kunst.tick(self, dt)

## Nach einer Wand ist nie mehr Schwung da als davor: Tempo, Hochspringen und Rollen bleiben begrenzt
func _wand_ruhe() -> void:
	if crash.wand_t < 0.45: var h := Vector2(_v.x, _v.z).limit_length(crash.wand_v); _v = Vector3(h.x, minf(_v.y, maxf(crash.wand_vy, 0.0) + 0.6), h.y)
	var X := _B.x; var fl := Vector3(X.z, 0.0, -X.x); if fl.length_squared() < 0.05: return
	fl = fl.normalized(); var w := _w.dot(fl); _w += fl * (clampf(w, -_wand_roll() * 1.3, _wand_roll() * 1.3) - w)

## Bordstein hinauf oder in Schraeglage hinunter: Es wippt drueber, aber kein Rad schnellt hoch. Sonst schluege die Kante das leichte Ende einen halben Meter in die Luft (Nase 50 Grad hoch oder runter)
func _kante_ruhig() -> void:
	var X := _B.x; var w := _w.dot(X) + _rz * X.y; var th := asin(clampf(-_B.z.dot(ground_n), -1.0, 1.0)); var weg := KANTE_NICK * (1.0 - smoothstep(0.08, 0.22, absf(th)))
	var d := clampf(w, -(weg if th < 0.0 else KANTE_NICK), weg if th > 0.0 else KANTE_NICK) - w; if d == 0.0: return
	_w += X * d; if wf.contact != wr.contact: _v += (X * d).cross(_x - (wr.cp if wr.contact else wf.cp)) * smoothstep(0.1, 0.35, absf(st.lean))      # dreht um das Rad, das noch steht

func _wand_roll() -> float: return lerpf(WAND_ROLL, 9.0, smoothstep(WAND_T * 0.4, WAND_T, crash.wand_t))

## Loses Teil vor dem Rad: bekommt den Gegenstoss
func _gegenstoss(wh: Wheel) -> void:
	if wh.jr != Vector3.ZERO and is_instance_valid(wh.rb): wh.rb.apply_impulse(wh.jr.limit_length(wh.rb.mass * (_v.length() + 1.0)), wh.p1 - wh.rb.global_position)
	wh.jr = Vector3.ZERO; wh.rb = null

func _env() -> void:
	var s: Variant = _game("state"); var kind := "klar"
	if s is Dictionary: kind = str(s.get("weather", "klar"))
	wet = move_toward(wet, 1.0 if kind in ["regen", "gewitter"] else (0.15 if kind == "nebel" else 0.0), 0.05)
	var c: Variant = _game("settings"); if c is Dictionary and drive.is_empty(): var vorher := motor.echt and not motor.auto; assist = _regel("assist"); gas_hebt = strom != null or bool(c.get("wheelie_gas", true)); antippen = strom != null or motor.vario or bool(c.get("wheelie_selbst", false)); motor.auto = c.get("auto_shift", true); motor.echt = c.get("kupplung_echt", false); _pannen = _regel("pannen"); _echt_an(vorher)
	if c is Dictionary: lenk.art = Lenkung.ARTEN.get(str(c.get("lenkung", "normal")), Lenkung.ARTEN.normal)
	motor.hilfe = assist > 0.15
	var w: Variant = _game("world"); _grund = null
	if w and w.get("sys") is Dictionary and w.sys.has("ground") and w.sys.ground.has_method("surface"): _grund = w.sys.ground

## Strahlen im Radfaecher: 1 x zum Boden, 1 x flach voraus als Vorposten. Nur wenn der etwas findet (Bordstein, Rampe, Wand) oder der Boden springt: 9 x im Faecher
func _probe(wh: Wheel, hub: Vector3, axle: Vector3, first: bool, dt: float) -> void:
	var up := wh.n0 if wh.contact and wh.hit else Vector3.UP                     # nicht wh.cn: an einer Kante zeigt das nach hinten, der Strahl traefe die Bordsteinwand
	var dn := axle * axle.dot(up) - up
	if dn.length_squared() < 0.03: dn = -_B.y
	dn = dn.normalized(); var fw := axle.cross(dn)
	_q.from = hub - dn * 0.22; _q.to = hub + dn * (wh.R + 0.14 + wh.heb)
	var r := _space.intersect_ray(_q); var alt := wh.hit
	if not r.is_empty() and _leicht(r.collider, hub): _q.from = hub - dn * 0.22; _q.to = hub + dn * (wh.R + 0.14 + wh.heb); r = _space.intersect_ray(_q)
	wh.hit = not r.is_empty(); wh.ob = 0; wh.rbf0 = 1.0; if first and wh.nah > 0: wh.nah -= 1
	if wh.hit and absf((r.normal as Vector3).dot(dn)) < 0.42: wh.hit = false; wh.nah = 5      # steile Wand ist kein Boden: das macht der Faecher
	if wh.hit:
		var pos: Vector3 = r.position; var n: Vector3 = r.normal; var col: Object = r.collider
		if n.dot(dn) > 0.0: n = -n
		var hoch := (pos - wh.p0).dot(wh.n0)
		if not alt or absf(hoch) > 0.012: wh.nah = maxi(wh.nah, 4)
		if alt and hoch > 0.012 and hoch < 0.26 and n.y > 0.95 and n.dot(wh.n0) > 0.985:
			wh.heb = maxf(0.0, wh.heb - hoch); wh.stufe_t = 0.10      # Im Kratzen gibt das Heck am Bordstein nach und steigt danach weich hinauf (heb), sonst knallt es hoch. Absatz im Belag: genauso weich nehmen wie einen Bordstein
		# Haarriss im Strassennetz: ein paar mm hohe, steile Kante. Sie schleuderte das Moped mitten auf der Strasse hoch. Erst wenn es ueber 6 cm steil bleibt, ist es wirklich eine Schraege
		if alt and n.dot(wh.n0) < 0.9 and absf(hoch) < 0.025 and wh.steil < 0.06 and not col is RigidBody3D: wh.steil += (pos - wh.p0).length(); n = wh.n0
		else: wh.steil = 0.0
		wh.p0 = pos; wh.n0 = n
		if col is RigidBody3D and n.y < 0.7: wh.rb = col; wh.rbf0 = clampf(wh.rb.mass / 90.0, 0.03, 1.0)
		if first:
			wh.boden_t -= dt; var id := col.get_instance_id()
			if id != wh.boden_id or wh.boden_t <= 0.0: wh.boden_id = id; wh.boden_t = 0.1; _surface(wh, col, pos)
			wh.gv = Vector3.ZERO
			if col is RigidBody3D: wh.gv = (col as RigidBody3D).linear_velocity
			elif col is AnimatableBody3D or col.has_meta(&"velocity"): wh.gv = col.get_meta(&"velocity", Vector3.ZERO)
	elif alt: wh.nah = maxi(wh.nah, 4)
	if first and wh.nah <= 0:
		var weit := wh.R + 0.10 + absf(wh.vl) * dt * 1.5; var a := hub + dn * (wh.R - 0.022)
		if wh.vl > -0.4:
			_q.from = a; _q.to = a + fw * weit
			if not _space.intersect_ray(_q).is_empty(): wh.nah = 5
		if wh.nah <= 0 and wh.vl < 0.4:
			_q.from = a; _q.to = a - fw * weit
			if not _space.intersect_ray(_q).is_empty(): wh.nah = 5
	wh.stufe = false; if first: wh.stufe_t -= dt
	if wh.nah > 0 or not wh.hit: _faecher(wh, hub, axle, dn, fw, dt)

## Loses, leichtes Zeug (Kiste, Huetchen, Tonne) ist kein Hindernis: Das Rad schiebt es weg, statt daran hochzusteigen. true = ab jetzt fuer die Raeder unsichtbar
func _leicht(o: Object, hub: Vector3) -> bool:
	if not o is RigidBody3D or (o as RigidBody3D).mass > LEICHT: return false
	var k := o as RigidBody3D
	if not _lose.has(k): _lose[k] = [Vector2(k.global_position.x - hub.x, k.global_position.z - hub.z).length(), 0.0]; _q.exclude = _q.exclude + [k.get_rid()]; add_collision_exception_with(k)
	return true
func _wegschieben(dt: float) -> void:
	var weg := false
	for k in _lose.keys():
		if not is_instance_valid(k): _lose.erase(k); weg = true; continue
		var rb: RigidBody3D = k; var z: Array = _lose[k]; z[1] += dt; var ran := false
		for wh: Wheel in [wf, wr]:
			var r := rb.global_position - (_x + _B * (wh.hub + wh.ax * wh.s - com)); r.y = 0.0
			if r.length() > float(z[0]) + 0.03: continue
			ran = true; var vr := _v - rb.linear_velocity; vr.y = 0.0; var dir := (r.normalized() + vr.normalized() * 1.5).normalized(); var t := vr.dot(dir)
			if t > 0.05: var j := dir * (rb.mass * M / (rb.mass + M) * t * 1.15); rb.apply_central_impulse(j + Vector3.UP * minf(j.length() * 0.18, rb.mass * 2.0)); _v -= j / M; if t > 2.0: rumble(0.3)
		if not ran and z[1] > 0.4: _lose.erase(k); weg = true; remove_collision_exception_with(rb)
	if weg: _q.exclude = [get_rid()] + _lose.keys().map(func(q: RigidBody3D) -> RID: return q.get_rid())

func _faecher(wh: Wheel, hub: Vector3, axle: Vector3, dn: Vector3, fw: Vector3, dt: float) -> void:
	var reach := wh.R + 0.012; var far := reach + absf(wh.vl) * dt * 0.62 + 0.02
	var best := 0.0015; var r: Dictionary; var vor := wh.vl * dt * 0.62
	for i in 9:
		var d := dn * _cos[i] + fw * _sin[i]
		_q.from = hub; _q.to = hub + d * far
		r = _space.intersect_ray(_q)
		if r.is_empty() or _leicht(r.collider, hub): continue
		var pos: Vector3 = r.position; var n: Vector3 = r.normal
		if n.dot(d) > 0.0: n = -n
		if wh.hit and absf((pos - wh.p0).dot(wh.n0)) < 0.005 and n.dot(wh.n0) > 0.99: continue
		wh.nah = 5
		var hv := hub + fw * vor * maxf(_sin[i], 0.0)                              # wo die Nabe bis zum naechsten Nachsehen sein wird: die Kante rechtzeitig merken
		var pn := 0.0; var kind := 2; var q1 := pos; var nn := -d
		if n.dot(dn) > -0.62:                                                      # steile Flaeche: wo ist die Oberkante?
			_q.from = pos - n * 0.03 - dn * 0.5; _q.to = pos - n * 0.03 + dn * 0.02
			var t := _space.intersect_ray(_q)
			if not t.is_empty() and (t.position - hub).dot(dn) > 0.0:
				q1 = pos + dn * ((t.position - pos).dot(dn)); var e := hv - q1; e -= axle * axle.dot(e); pn = wh.R - e.length(); nn = e.normalized()
			else:
				kind = 1; nn = n
		else:
			var ds := (axle * axle.dot(n) - n).normalized()
			if ds.dot(d) > 0.965: kind = 1; nn = n
			else: pn = wh.R - (pos - hv).length()
		if kind == 1:
			var c := (axle * axle.dot(nn) - nn)
			if c.length_squared() < 0.02: continue
			pn = wh.rc - (hv + c.normalized() * (wh.R - wh.rc) - pos).dot(nn)
		if pn > best:
			best = pn; wh.ob = kind; wh.p1 = q1; wh.n1 = nn; var o: Object = r.collider; var ho := (q1 - wh.p0).dot(wh.n0)
			wh.stufe = kind == 2 and wh.hit and wh.n0.y > 0.95 and ho > 0.02 and ho < 0.26 and (n.y < 0.75 or n.dot(wh.n0) > 0.98)      # Bordstein ja, Rampe nein
			if wh.stufe: wh.stufe_t = 0.10
			wh.rbf = 1.0
			if o is RigidBody3D: wh.rb = o; wh.rbf = clampf(wh.rb.mass / 90.0, 0.03, 1.0)

## Harte Landung: Der Reifen ist platt bis auf die Felge. Ab da wird es steif, der Stoss verpufft in Reifen, Felge und Beinen, und zurueck kommt fast nichts.
func _durchschlag(f: float, pen: float, vn: float) -> float:
	var x := pen - FELGE_AB; f += 4.0e5 * x + 1.4e7 * x * x
	return f - 3600.0 * minf(x * 40.0, 1.0) * vn if vn < 0.0 else f * (1.0 - FELGE_WEG * smoothstep(0.0, FELGE_AB * 1.5, x) * minf(vn * 2.0, 1.0))

## Ein Rad, ein Teilschritt: Reifenfeder, Reifenkraefte (Schlupf + Sturz, Reibungskreis), Radaufhaengung, Raddrehung
func _wheel(wh: Wheel, axle: Vector3, h: float) -> void:
	var a := _B * wh.ax; var s := wh.s; var sd0 := wh.sd; var R := wh.R; var ww := wh.w; var T_vor := _T
	var rh := _B * (wh.hub + wh.ax * s - com); var hub := _x + rh
	var vh := _v + _w.cross(rh) + a * sd0 - wh.gv
	var Nv := Vector3.ZERO; var cpw := Vector3.ZERO; var sum := 0.0; var pen_max := 0.0
	if wh.hit:
		var n0 := wh.n0; var d := axle * axle.dot(n0) - n0; var l := d.length()
		if l > 0.12:
			var rcr := wh.rc; var c := hub + d * ((R - rcr) / l)
			var pen := rcr - (c - wh.p0).dot(n0) + wh.heb
			if wh.rough > 0.0:
				var u := (wh.p0.x * 0.83 + wh.p0.z * 0.56 + (hub.x - wh.p0.x) * 0.83 + (hub.z - wh.p0.z) * 0.56) * wh.wave; var u2 := (hub.z * 0.83 - hub.x * 0.56) * wh.wave
				pen += wh.rough * (sin(u) + sin(u2 * 1.13 + 1.7) + 0.6 * sin(u * 2.37 + u2 * 0.4))
			if wh.eiert > 0.0: pen += wh.eiert * sin(wh.angle)
			if pen > 0.0:
				if wh.rbf0 < 1.0: pen = minf(pen, 0.10)
				var vn := vh.dot(n0); var f := maxf(0.0, wh.kt * pen * (1.0 + pen * 6.0) - CT * vn) * wh.rbf0
				if pen > FELGE_AB and wh.rbf0 >= 1.0: f = _durchschlag(f, pen, vn)
				if wh.rbf0 < 1.0 and wh.rb: wh.jr -= n0 * f * h
				Nv = n0 * f; cpw = (c - n0 * (rcr - pen + wh.heb)) * f; sum = f; pen_max = pen
	if wh.ob > 0 and (wh.ob > 1 or crash.wand_t > 0.3):
		var n := wh.n1; var pen := 0.0; var c := wh.p1
		if wh.ob == 1:
			var d := axle * axle.dot(n) - n; var l := d.length()
			if l > 0.12: d /= l; c = hub + d * (R - wh.rc); pen = wh.rc - (c - wh.p1).dot(n); c -= n * (wh.rc - pen)
		else:
			var e := hub - wh.p1; e -= axle * axle.dot(e); var l := e.length()
			if l > 0.03: n = e / l; pen = R - l
			if wh.stufe: var q := Vector3(axle.x, 0.0, axle.z).normalized(); n = (n - q * n.dot(q)).normalized()      # hebt das Rad hinauf, drueckt es aber nicht zur Seite weg
		if pen > 0.0:
			pen = minf(pen, 0.10)
			var vn := vh.dot(n); var f := maxf(0.0, wh.kt * pen * (1.0 + pen * 6.0) - CT * vn) * wh.rbf
			if pen > FELGE_AB and vn > 0.0: f *= 1.0 - FELGE_WEG * 0.6 * smoothstep(FELGE_AB, FELGE_AB * 2.5, pen) * minf(vn * 2.0, 1.0)      # Kante: der Schlag bleibt, nur das Hochschnellen wird kleiner
			if wh.rbf < 1.0 and wh.rb: wh.jr -= n * f * h
			Nv += n * f; cpw += c * f; sum += f; pen_max = maxf(pen_max, pen)
	var Fc := Vector3.ZERO; var tx := 0.0; var fxx := 0.0; var N := 0.0
	wh.contact = sum > 0.0; wh.pen = pen_max
	if sum > 0.0:
		N = Nv.length(); var n := Nv / maxf(N, 0.001); var mehr := M * STUFE_G * clampf(0.292 / wh.R, 1.0, 1.25) if wh.stufe_t > 0.0 else (N_MAX if wh.ob > 0 else N_MAX * 5.0)
		if N > mehr: Nv *= mehr / N
		N = minf(N, minf(N_MAX, mehr)); var cp := cpw / sum; var rc := cp - _x
		wh.cp = cp; wh.cn = n
		var t := n.cross(axle).normalized(); var sd := t.cross(n)
		var vc := _v + _w.cross(rc) + a * sd0 - wh.gv
		wh.vel = vc; var vl := vc.dot(t); var vs := vc.dot(sd); wh.vl = vl; wh.vs = vs
		var roll := ww * R; var sx := roll - vl; wh.slip = sx
		# Reifenverformung (Relaxationslaenge): haelt auch im Stand am Hang
		var tr := absf(roll)
		var ux := (wh.ux + sx * h) / (1.0 + h * tr / SIG_X); var uy := (wh.uy - vs * h) / (1.0 + h * tr / SIG_Y)
		var kx := ux / (SIG_X * KAPPA_P); var ky := uy / (SIG_Y * ALPHA_Q)
		var rho := kx * kx + ky * ky
		if rho > 16.0: var c := 4.0 / sqrt(rho); ux *= c; uy *= c; kx *= c; ky *= c
		wh.ux = ux; wh.uy = uy
		var mu := wh.mu * wh.aid; var lim := mu * N; var qu := maxf(wh.quer * wh.qaid, 1.0)
		var ca := -axle.dot(n)                                                  # + = Rad neigt sich nach rechts
		ky += CAMBER * ca / maxf(sqrt(1.0 - ca * ca), 0.3) / (2.0 * mu * qu) * minf(absf(vl) * 0.4, 1.0)
		rho = sqrt(kx * kx + ky * ky)
		var fy := 0.0
		if rho > 1e-6:
			var g := lim * (2.0 / (1.0 + rho * rho) if rho < 1.0 else (RUTSCH + (1.0 - RUTSCH) * exp(-(rho - 1.0) * 0.9)) / rho)
			fxx = g * kx; fy = g * ky * qu
		var dmp := 380.0 * minf(N / 700.0, 1.5) / (1.0 + tr * 0.6)               # Daempfung nahe Stillstand
		fxx += dmp * sx; fy -= dmp * (1.0 + 5.0 * minf(tr * 0.5, 1.0)) * vs
		var ft := fxx * fxx + fy * fy / (qu * qu)
		if ft > lim * lim: ft = lim / sqrt(ft); fxx *= ft; fy *= ft
		wh.Fy = fy; tx = -fxx * R
		Fc = Nv + t * fxx + sd * fy
		_T += (rc - rh).cross(Fc)                                                # Hebel Aufstandspunkt -> Nabe
	else: wh.Fy = 0.0; wh.ux *= 0.98; wh.uy *= 0.98; wh.slip = 0.0
	wh.N = N; wh.Fx = fxx; wh.Nf += (N - wh.Nf) * h * 45.0
	# Federbein. Die Daempfung wird implizit gerechnet, damit der Anschlag auch mit groben Teilschritten nicht springt
	var x := s / wh.trav; var fs := wh.pre + wh.k * s * (1.0 + wh.prog * x * x)
	if x > 0.86: var e := (x - 0.86) * wh.trav; fs += 90000.0 * e + 2.2e6 * e * e
	var cd := wh.comp
	if sd0 > 0.0:
		if x > 0.72: cd += ANSCHLAG * minf((x - 0.72) * 4.0, 1.0)
	else:
		cd = wh.reb
		if x > 0.55: cd += ANSCHLAG * 0.3 * minf((x - 0.55) * 3.0, 1.0)              # der Puffer gibt den Schlag nicht zurueck
	if not wh.front: fs += 0.22 * fxx                                            # Kettenzug stellt das Heck auf
	var fa := Fc.dot(a)
	if s <= 0.0 and N <= 0.0 and fs > 0.0 and sd0 <= 0.0: fs = 0.0; cd = 0.0
	var sd1 := (sd0 + (fa - fs) / MU_RAD * h) / (1.0 + cd / MU_RAD * h); fs += cd * sd1
	s += sd1 * h
	if s < 0.0:
		s = 0.0; sd1 = maxf(sd1, 0.0)
		if sum <= 0.0: fs = 0.0
		elif fa < 0.0: fs = fa                                                    # steht fast senkrecht: das Rad haengt am Anschlag und gibt alles weiter
	elif s > wh.trav:
		s = wh.trav; sd1 = minf(sd1, 0.0); fs = maxf(fs, fa)
	wh.s = s; wh.sd = sd1
	var P := Fc + a * (fs - fa)                                                  # quer zur Federachse starr, laengs nur Federkraft
	_F += P; _T += rh.cross(P)
	# Raddrehung: Antrieb, Bremse, Rollwiderstand
	var J := wh.J; var tb := wh.tb + wh.crr * N * R + 0.12
	var hard := absf(ww) > 2.5 * tb / J * h
	var ext := tx - (signf(ww) * tb if hard else 0.0)
	var td := 0.0 if wh.front else motor.step(h, ww, ext, J)
	var w1 := ww + (td + ext) / J * h
	if not hard: w1 = move_toward(w1, 0.0, tb / J * h)
	elif signf(w1) != signf(ww) and wh.tb > 5.0: w1 = 0.0
	w1 = clampf(w1, -400.0, 400.0); wh.w = w1
	_T += axle * (J * (w1 - ww) / h) + _w.cross(axle * (J * w1))                 # Gegenmoment (Gas hebt die Nase in der Luft, Bremse senkt sie) und Kreiselmoment
	if (_wh > 0 and not wh.front or _sto and wh.front) and _pendel: _T -= axle * axle.dot(_T - T_vor)                 # im Wheelie rechnet _wheelie() das Nicken komplett (Zug und Schwerkraft), sonst zaehlte es doppelt und die Federn wackelten hinein

# --- Fahrer, Balance, Assistenz -----------------------------------------------------------------------------------------
func _assists(dt: float) -> void:
	var X := _B.x; var fwd := -_B.z
	var fl := Vector3.UP.cross(X); fl = fl.normalized() if fl.length_squared() > 0.01 else fwd
	var vf := _v.dot(fl); var v := absf(vf); var A := assist
	var front := wf.contact; var rear := wr.contact
	_front_t = 0.0 if front else _front_t + dt; _rear_t = 0.0 if rear else _rear_t + dt
	var air := not front and not rear
	_air_ago = 0.0 if _air_t > 0.3 else _air_ago + dt
	_air_t = _air_t + dt if air else 0.0
	var wand := front and wf.cn.y < 0.6 or wf.ob == 1 and wf.n1.y < 0.4; _wand_t = 0.0 if wand else _wand_t + dt      # Vorderrad steht an einer Wand oder am Auto
	var gn := (wf.cn if front and wf.cn.y > 0.5 else Vector3.ZERO) + (wr.cn if rear and wr.cn.y > 0.5 else Vector3.ZERO)      # eine Wand ist kein Boden
	if gn.y > 0.0: ground_n = ground_n.lerp(gn.normalized(), 1.0 - exp(-dt * 26.0)).normalized()
	elif wand: ground_n = ground_n.lerp(Vector3.UP, 1.0 - exp(-dt * 8.0)).normalized()
	wf.aid = 1.0; wr.aid = 1.0
	_boost(dt, fwd, front or rear)
	_waerme(dt); _feuer(dt)
	var drag := 0.6 * float(p.cda) * (0.80 if _lean_z < -0.3 and v > 8.0 and not _sto else 1.0) * (1.25 if st.trick == "superman" else 1.0) * (1.0 + 0.12 * _soz / 65.0)
	if vf > 6.0 and (_ab_v > 0.0 or _ab_h > 0.0):                                # Bugspoiler und Heckfluegel druecken die Raeder auf die Strasse
		var stau := 0.6 * vf * vf * (0.4 if air else 1.0); var dv := stau * _ab_v; var dh := stau * _ab_h
		_F -= _B.y * (dv + dh); _T += X * (dh * (_L2 + 0.10 - com.z) - dv * (_L2 - 0.05 + com.z))
	_F -= _v * _v.length() * drag; _T += (_B.y * 0.12).cross(-_v * _v.length() * drag)
	if st.crashed:
		wr.heb = move_toward(wr.heb, 0.0, dt * 1.2); wf.tb = 4.0; wr.tb = 6.0; motor.control(dt, 0.0, 1.0, wr.w, true, true); _steer = move_toward(_steer, 0.55 * signf(X.y), dt * 2.0); _wh = 0; _sto = false; _kurs_ok = false; _phi_t = 0.0; _phi_td = 0.0
		_sp = 0; huepfer = false; st.hocke = 0.0
		if _B.y.y > 0.45: _T += Vector3.UP.cross(X).normalized() * (I.z * 6.0 * signf(-X.y))                # ohne Fahrer kippt es weg
		return
	var phi := asin(clampf(-X.y, -1.0, 1.0)); var phid := -(_w.cross(X)).y / maxf(cos(phi), 0.25)
	var q := _w.dot(X) - _w.y * X.y                                                # Nickrate ohne den Anteil, den die Kurve selbst macht
	st.lean = phi; st.pitch = asin(clampf(fwd.dot(ground_n), -1.0, 1.0)); if _B.y.dot(ground_n) < 0.0: st.pitch = signf(st.pitch if st.pitch != 0.0 else 1.0) * PI - st.pitch
	_springen(dt, X, phi, q, front, rear)
	var gas := _gas * _f_gas if klemmer <= 0.0 else 0.0; var bf := _fbrake; var br := _brake
	_burnout(dt, vf, air, front, rear); if _bo_an: br = 0.0; bf = 0.0; _stand = -0.45      # W und S im Stand: vorn fest, hinten dreht durch
	var beides := br > 0.2 and _gas > 0.05 and _hand < 0.1                          # in Fahrt gewinnt die Bremse immer. Nur mit Handbremse und im Stand mit gezogener Kupplung (hochdrehen) bleibt das Gas
	if beides and _wh != 1 and (strom or _clutch < 0.5 or vf > 0.7 or _sto_zu): gas *= 1.0 - smoothstep(0.2, 0.45, br)
	if huepfer and air and wr.w * wr.R > maxf(vf, 0.0) + 0.6: gas = 0.0; wr.w = lerpf(wr.w, maxf(vf, 0.0) / wr.R, minf(dt * 12.0, 1.0))      # beim Huepfen dreht das Rad in der Luft nicht hoch: sonst schoebe es beim Aufkommen an
	# Bremse: S bremst beide Raeder, im Stand schieben die Fuesse rueckwaerts
	var back := br > 0.3 and _gas < 0.1 and vf < 0.6 and not air and _clutch < 0.5
	if br > 0.3 and vf > 1.0: _stand = -0.45                                      # wer bis zum Stand bremst, bleibt erst einmal stehen
	if back:
		_stand += dt
		if _stand > 0.25: br = 0.0; if vf > -1.7: _F -= fl * M * 1.6 * _brake
	elif br < 0.1: _stand = 0.0
	var kur := minf(1.08 * absf(vf * _rz) / (G * maxf(minf(wf.mu * wf.quer, wr.mu * wr.quer), 0.2)), 0.95) if A > 0.2 else 0.0
	var gl := 1.0 - exp(-dt * 7.0); _nf_g += (wf.Nf - _nf_g) * gl; _nr_g += (wr.Nf - _nr_g) * (gl if wr.Nf > _nr_g else 1.0 - exp(-dt * 16.0))      # Radlast geglaettet: sonst pumpt die Bremse mit den Federn
	var hinten_n := clampf(lerpf(wr.Nf, _nr_g, kur) / (70.0 + 440.0 * kur), 0.15, 1.0) if A > 0.2 else 1.0                                    # Hinterrad wird leicht: vorn nachlassen, damit S und Vorderbremse nie das Heck heben
	var tb_r := float(p.bremse_h) * br; var tb_f := float(p.bremse_v) * maxf(bf, br) * hinten_n
	_qh = move_toward(_qh, 1.0 - 0.62 * _hand, dt * (9.0 if _hand > 0.3 else 2.2)); wr.qaid = _qh; wf.qaid = 1.0                                          # Handbremse: das Heck darf quer
	if _hand > 0.05:
		wr.aid = lerpf(1.0, 0.36 if gas > 0.25 and v < 4.0 else (0.60 if gas > 0.25 else 0.72), _hand)
		if gas > 0.25:
			if v < 4.0: tb_f = maxf(tb_f, float(p.bremse_v) * 0.55 * _hand)           # Burnout: vorn halten, hinten drehen
		else: tb_r = maxf(tb_r, 420.0 * _hand)
	if _burn > 0.0:
		wr.aid = minf(wr.aid, lerpf(1.0, _bo_haft() * (0.30 if _bo_ruck else 1.0), smoothstep(0.0, 0.6, _burn))); gas *= 1.0 - 0.95 * _burn * smoothstep(12.0, 17.0, wr.slip); if _bo_an: gas *= smoothstep(0.2, 1.0, _burn) * (0.45 if _bo_zeit > 0.95 and _bo_leer > 0.2 and not motor.gezogen() and motor.seit_knall > 0.4 else 1.0); tb_f = float(p.bremse_v); tb_r = 0.0
	tb_f *= _fb_v; tb_r *= _fb_h
	if gas < 0.03 and br < 0.05 and bf < 0.05 and (v < 0.5 or (vf < 0.0 and vf > -2.5)) and not air and not back and not (_liegt and _gas > 0.3): tb_r = maxf(tb_r, 60.0); tb_f = maxf(tb_f, 40.0)   # Fuss am Boden
	if _gas < 0.2: _schub_t = 0.0
	if _liegt and _gas > 0.3 and front and rear and v < SCHIEB_V + 0.5 and absf(phi) < 0.4 and br < 0.1:
		_schieben(dt, fl, v); _schub_t += dt; if _schub_t > 1.6: gas = 0.0      # merkt, dass nichts ankommt, und laesst den Motor in Ruhe
	elif gas > 0.4 and front and rear and v < 2.4 and absf(phi) < 0.3 and _hand < 0.1 and _burn <= 0.0 and _clutch < 0.1 and motor.gear > 0 and not motor.elektro: _F += fl * (150.0 * (1.0 - v / 2.4))      # mit den Fuessen anschieben (Berg!)
	if A > 0.15 and not air and _wh != 1 and not wh_modus and _hand < 0.1 and v > 1.5:      # Kurve: der Reifen kann nicht alles auf einmal. Ein starker Motor laesst Kraft weg, solange die Taste gehalten wird. Schwache Mopeds merken davon nichts
		var ls := smoothstep(0.17, 0.50, absf(st.lean));      # zaehlt nur die Schraeglage, nicht die Taste: wer lenkt, behaelt sein Gas
		_kz_b += ((vf - _kz_v) / dt - _kz_b) * minf(dt * 8.0, 1.0)
		_kz_auf = clampf(_kz_auf + (KURVE_ZUG * 0.4 - _kz_b) * dt, 0.0, 1.0) if ls > 0.5 and _gas > 0.3 else 0.0      # wird sie trotzdem langsamer (Motor im Drehzahlloch), gibt er wieder mehr Gas
		var raus: bool = absf(blick.winkel) < 0.14 if blick.da else blick.abzweig > 900.0 and not blick.eben_ecke(1.5)      # steht wieder laengs zur Strasse (oder faehrt frei auf einem Platz): die Ecke ist vorbei
		var eck: bool = blick.ecke or blick.abzweig < 3.0 or blick.eben_ecke()      # gerade in einer richtigen Ecke oder mitten auf der Kreuzung
		var tk := lenk.stark if motor.elektro else 0.0; _kz_w += (lenk.gier - _kz_w / TK_MERKT) * dt; var darf := minf((KURVE_ENG if eck and (motor.elektro or motor.vario) else KURVE_ZUG) * M / maxf(motor.zug_voll(wr.w), 60.0), 1.0)
		_kz_ls = maxf(ls * maxf(smoothstep(TK_ECKE.x, TK_ECKE.y, absf(_kz_w)), 1.0 - smoothstep(9.0, 12.0, v) if eck else 0.0), _kz_ls - dt / (TK_T.x if raus else TK_T.y)) if tk > 0.0 else 0.0
		if ls > 0.0: gas = minf(gas, lerpf(1.0, lerpf(darf, 1.0, _kz_auf), ls))
		if _kz_ls > 0.0: gas = minf(gas, lerpf(1.0, pow(darf, _kz_ls), tk))      # Traktionskontrolle, nur E Ride: nach einer richtigen Ecke kommt die Kraft in TK_T Sekunden zurueck, erst wenig, dann alles. Benziner nie: die fallen sonst aus dem Drehzahlband und haengen eine Sekunde fest
	else: _kz_ls = 0.0; _kz_w = 0.0
	_kz_v = vf
	# Wheelie / Stoppie
	pitch_bal = 1.0; kraft = Motor.hebt(p, motor.nm_hebt() * motor.gut, motor.gears[motor.gear], M, com0.y, com0.z)
	if strom: strom.takt(self, dt)
	if tank: tank.takt(self, dt)
	_modus(dt)
	var sb := _stoppie(dt, q, fl, vf, phi, front, rear)
	if sb >= 0.0: tb_f = sb * _fb_v; tb_r = 0.0; gas = minf(gas, 0.0 if not rear else 1.0)
	elif (not air or _wh > 0) and not _bo_an and not (_wh == 0 and _burn > 0.0 and wr.slip > 0.8 and st.pitch < 0.12): gas = _wheelie(dt, q, fl, gas, rear)
	if st.crashed: return
	if _wh > 0 and not front: tb_f = 0.0; tb_r = minf(tb_r, float(p.bremse_h) * 0.5) * _wbr
	if _wh != 1 or _rear_t > (SC_LUFT if scrape else 0.15): scrape = false; _sc_voll = 0.0; wr.heb = move_toward(wr.heb, 0.0, dt * 1.2)
	if front and not rear and not _sto and _wh == 0:                                 # Heck ist ungewollt oben: sofort weich zurueck
		if _wand_t < 0.5 and A > 0.15 and st.pitch < 0.0:                               # gegen die Wand gefahren: der Fahrer stuetzt sich ab, das Heck kommt nur kurz hoch
			_T += X * ((I.x + M * 0.55) * clampf(-64.0 * st.pitch - 13.0 * q, -10.0, 60.0) * minf(A * 1.7, 1.0))
		else: _T += X * ((I.x + M * 0.55) * clampf(-50.0 * minf(st.pitch + 0.06, 0.0) - 11.0 * q / maxf(1.0 - X.y * X.y, 0.4), -14.0, 40.0) * A * clampf(_rear_t * 12.0, 0.0, 1.0)) - X * (40.0 * q)
		if A > 0.15: tb_f *= clampf(1.0 + (st.pitch + 0.13) * 9.0, 0.0, 1.0)       # bis 7 Grad ist das nur Eintauchen
	# Blockierschutz (je nach Fahrhilfe) - ohne Hilfe blockiert das Vorderrad wirklich. In der Kurve bleibt genug Haftung fuer die Kurve uebrig: Bremsen bringt nichts Ueberraschendes
	if A > 0.25:
		var rest := sqrt(1.0 - kur * kur)
		if front: tb_f = minf(tb_f, (0.97 * wf.mu * lerpf(wf.Nf, minf(wf.Nf, _nf_g * 1.15), kur) * wf.R * rest + 6.0) * (_fb_v if v > 0.6 else 1.0))      # verschlissene Belaege merkt man auch, wenn die Bremse sonst mehr koennte als der Reifen
		if _hand < 0.1 and (rear or front): tb_r = minf(tb_r, ((1.0 - 0.35 * kur) * wr.mu * minf(wr.Nf, _nr_g * 1.25) * wr.R * rest + 5.0) * (_fb_h if v > 0.6 else 1.0))
		if v > 1.2:                                                                    # Rad wird zu langsam: loslassen, bis es wieder rollt
			if front: tb_f *= clampf(1.0 - (-wf.slip / v - 0.12) * 5.0, 0.1, 1.0)
			if _hand < 0.1: tb_r *= clampf(1.0 - (-wr.slip / v - 0.12) * 5.0, 0.0, 1.0) if rear else 0.3
	_bk += (maxf(-wf.Fx - wr.Fx, 0.0) - _bk) * (1.0 - exp(-dt * 45.0))
	if A > 0.2 and sb < 0.0 and front and _wh == 0:                                 # hart gebremst: der Fahrer rutscht nach hinten und haelt das Heck unten. Darum zaehlen bessere Bremsen bis zur Grenze der Reifen
		var zuviel := _bk * maxf(_x.y - wf.cp.y, 0.2) - M * G * (maxf((wf.cp - _x).dot(fl), 0.05) - HECK * float(p.radstand)); if zuviel > 0.0: _T += X * minf(zuviel, M * 9.0)
		if q < 0.0 and _bk > M * 1.5: _T -= X * (q * (I.x + M * 0.3) * 14.0 * (1.0 - smoothstep(0.10, 0.32, wr.Nf / (M * G))))      # und die Nase taucht satt ein statt zu nicken
	wf.tb = tb_f; wr.tb = tb_r
	# Gas: Schlupfhilfe nur in Schraeglage (verhindert unfaire Highsider), Burnouts bleiben moeglich
	if A > 0.2 and _hand < 0.1 and absf(phi) > 0.18 and wr.slip > 0.8: gas *= clampf(1.0 - (wr.slip - 0.8) * 0.45 * absf(phi) * 1.6, 0.25, 1.0)
	motor.kick = _held and not st.wheelie
	var oben := _wh == 1 or _front_t > 0.04 and st.pitch > 0.10; motor.schleif = 1.0 if _wh > 0 else 0.0      # Vorderrad oben: die Automatik laesst den Gang drin ...
	if oben and motor.gear < motor.gears.size() - 1:
		var x := kraft * motor.gears[motor.gear + 1] / motor.gears[motor.gear]
		if _wh == 2 or x > 0.42 or x > 0.30 and motor.lim_lang > 0.3: oben = false      # ... ausser der naechste traegt das Vorderrad auch
	var traegt := 1; while traegt < motor.gears.size() - 1 and kraft * motor.gears[traegt + 1] > TRAEGT * maxf(motor.gears[motor.gear], 1.0): traegt += 1
	motor.traegt = traegt                                                         # hoechster Gang, der das Vorderrad noch traegt
	var hebel := _clutch; if strom or motor.vario: hebel = _clutch if _sto else 0.0
	if not strom: motor.sanft = antippen and _wm_zieh < 0.0; hebel = maxf(hebel, _selbst_kuppeln(dt, fl)); gas = minf(gas, _wm_gas)
	var bo_gang := _bo_an or _burn > 0.0 and wr.slip > 0.4                          # beim Burnout bleibt der Gang drin, und beim Losfahren schaltet er erst, wenn es greift
	var kurvig := _gas > 0.8 and gas < 0.6 and absf(st.lean) > 0.17 and motor.rpm() < float(p.n_max) * 0.93          # W ist ganz gedrueckt, nur die Kurvenhilfe nimmt Gas weg: nicht deshalb hochschalten und beim Herausziehen eine Viertelsekunde ohne Zug dastehen
	motor.control(dt, gas, hebel, wr.w, air or oben or bo_gang or kurvig, st.wheelie or air or _bo_an)
	if strom and A > 0.2 and _brake + _fbrake > 0.05: motor.reku *= clampf(1.0 - (-wr.slip / maxf(v, 1.0) - 0.05) * 9.0, 0.0, 1.0)      # die Motorbremse der E Ride darf das leichte Hinterrad beim Bremsen nicht festhalten
	if motor.knall_neu > 0.0: _knall(motor.knall_neu, motor.knall_e, fl)
	_anlassen(dt); _leerlauf(dt); _lernen(dt)
	st.throttle = _gas; st.brake_f = clampf(tb_f / maxf(1.0, float(p.bremse_v)), 0.0, 1.0); st.brake_r = clampf(tb_r / maxf(1.0, float(p.bremse_h)), 0.0, 1.0)
	st.brake_light = _brake > 0.05 or _fbrake > 0.05
	if air and (_air_t > 0.12 or _up_t < 0.2 or huepfer) and not (scrape and _wh == 1):                                      # kleine Huepfer (Kante, Schlagloch, Pflaster) faehrt er durch, als waere nichts
		_rz = _w.dot(Vector3.DOWN); _rz_alt = _rz; _fuehrt = 0.0
		_air(dt, X, fl, phi, phid, q); return
	_whip = 0.0; _whip_v = 0.0; _whip_x = Vector3.ZERO; _air_ref = atan2(-fl.x, -fl.z)
	_lenken(dt, X, fl, vf, phi, front, rear)

## BURNOUT: W und S zusammen im Stand, egal welche Taste zuerst kam. Der Fahrer haelt vorn fest, geht mit dem Gewicht nach vorn (BO_HAFT = so viel traegt das Hinterrad noch) und gibt Gas: Ob das Rad durchdreht, entscheidet die Kraft.
## Eine Serien-S51 schafft es nur mit Schwung aus der Kupplung (Umschalt halten, loslassen). A/D schwenkt das Heck langsam (_lenken). S loslassen = losfahren, das Rad dreht noch BO_NACH Sekunden durch. In Fahrt bremst S wie immer
func _burnout(dt: float, vf: float, air: bool, front: bool, rear: bool) -> void:
	var will := _brake > 0.3 and _gas > 0.3 and _hand < 0.1 and not air and _wh == 0 and not _sto and not wh_modus and (_clutch < 0.5 or not strom and not motor.vario) and klemmer <= 0.0 and not _liegt and _sp == 0
	if not will: _bo_t = 0.0; _bo_an = false
	elif not _bo_an: _bo_t = _bo_t + dt if absf(vf) < BO_AB and front and rear else 0.0; _bo_an = _bo_t > 0.06
	elif absf(vf) > BO_BIS: _bo_an = false; _bo_t = -0.5                            # rutscht weg (Berg, Eis): dann bremst S wieder
	_burn = move_toward(_burn, 1.0, dt * 6.0) if _bo_an else move_toward(_burn, 0.0, dt * (1.0 / BO_NACH if _gas > 0.3 and _brake < 0.3 and rear else 6.0))
	if _bo_an: _bo_kup = _bo_kup or motor.gezogen() or motor.seit_knall < 0.3
	else:
		_bo_leer = 0.0; _bo_zeit = 0.0; _bo_ruck = false; _bo_kup = _bo_kup and _burn > 0.0
		return
	if wr.slip > 1.5: rumble(0.25)
	_bo_zeit += dt; _bo_leer = 0.0 if wr.slip > 1.0 else _bo_leer + dt              # _bo_leer: so lange dreht es schon nicht (mehr) durch
	_bo_ruck = _bo_zeit > 0.55 and _bo_zeit < 0.95 and (_bo_ruck or _bo_leer > 0.5)  # zu schwach: Er nimmt hinten kurz das Gewicht weg, dann quietscht es wenigstens einmal
	if _bo_zeit > 1.6 and _bo_leer > 0.4 and (_bo_leer - dt <= 0.4 or _bo_zeit - dt <= 1.6): _hinweis("burnout", 2, "Burnout: zu wenig Kraft", "Halte dazu kurz [%s] und lass los, dann dreht das Rad durch." % _taste("kupplung") if not motor.vario and strom == null else "Mit stärkeren Teilen aus der Werkstatt dreht das Rad richtig durch.")

## So viel Halt hat das Hinterrad dabei. Zug gegen Gewicht im ersten Gang: Serie um 0,35, mit etwas Tuning ab 0,55, E Ride ueber 1. Schwache bekommen das Rad nur mit der Kupplung los, dann bleibt es aber los
func _bo_haft() -> float:
	var g: float = motor.gears[1] if not motor.vario else float(motor.p.i_max) * float(motor.p.achs)      # Roller: der Riemen wird lang, sobald das Rad dreht. Mit der Uebersetzung von jetzt haette es wieder Halt und wuerde zucken
	var z := motor.nm_peak * motor.gut * g * motor._eta / (wr.R * M * G); var h := lerpf(BO_HAFT, BO_HAFT * 0.72, smoothstep(0.9, 1.8, z))
	if motor.vario: h = minf(h, 0.80 * float(motor.zug_stand) * motor.gut / (0.6 * M * G))      # aus dem Stand zieht der Roller schwaecher. Sonst bliebe das Rad manchmal einfach stehen (Gleichgewicht aus Kupplung und Reifen)
	return lerpf(1.0 if not _bo_kup else BO_HAFT * 0.85, h, smoothstep(0.41, 0.47, z))

## Liegengeblieben: absteigen und schieben (Gas halten). Kommt jeden Berg hoch, nur langsam.
var _schritt := 0.0; var _schub_t := 0.0
func _schieben(dt: float, fl: Vector3, v: float) -> void:
	_schritt = fposmod(_schritt + dt * (4.0 + 1.6 * v), TAU)
	_F += fl * (M * (G * clampf(-ground_n.dot(fl), 0.0, 0.35) * 0.94 + 2.6 * maxf(1.0 - v / SCHIEB_V, -0.5) * _gas * (0.72 + 0.28 * sin(_schritt))))

## Kupplung losgelassen: Der Motor dreht zu schnell, die Kupplung rutscht und schiebt mit allem, was sie haelt, bis die Kurbelwelle eingefangen ist. So lange kommt mehr Zug an als vom Motor allein: das Vorderrad steigt.
## Schweres Moped, lange Uebersetzung, wenig Schwung = weniger. Ob es oben bleibt, entscheidet danach nur der Zug (_wheelie).
func _knall(k: float, e: float, _fl: Vector3) -> void:
	rumble(0.35 + 0.45 * k)
	if not wr.contact or _lean_z < -0.3 or _sto or _bo_an or motor.gear < 1 or st.crashed: return
	var sl := _schwung(motor.gears[motor.gear], wr.w, e, _fl); var stoss: float = sl.x * _sauber() * (SCHN_FOLGE[_schn] if _schn < SCHN_FOLGE.size() else 0.0); var lang := sl.y
	_schn += 1; _schn_t = 0.0; _schn_vorn = wf.contact                             # zaehlt, bis das Vorderrad wieder am Boden war und SCHN_RUHE vergangen ist
	_heiss_k = minf(1.6, _heiss_k + SCHN_HEISS * k * lerpf(0.3, 1.0, _sauber()) / clampf(motor._kup / maxf(motor.nm_peak * 2.0, 0.1), 0.6, 5.0)) if not wh_modus else 0.0
	if _heiss_k > 1.0: _hinweis("kup_heiss", 1, "Die Kupplung ist heiß", "Jetzt rutscht sie. Lass sie ein paar Sekunden in Ruhe. Eine stärkere hält mehr aus.")
	var stark := kraft * Motor.zurueck(p, M, com0.z) >= Motor.GAS_REICHT and float(p.schnalz) > 0.0
	if stoss <= 0.0 and not (stark and sl.x <= 0.0 and _schn == 1): return          # der Motor allein zieht schon mehr, als der Reifen traegt (170er): Der Schnalzer schiebt nichts mehr dazu, aber er will hoch und balancieren
	if stoss * lang < 0.12 and not stark: return      # so stark, dass Gas allein reicht: dann braucht es keinen Stoss
	_popp = stoss; _popp_t = lang
	_wh = 1; _wh_t = 0.0; _unruhe = 0.0; _wh_kup = true; _vorn_t = 0.0

## Wie sauber war der Schnalzer? Je weniger Kraft das Moped hat, desto laenger muss die Kupplung gezogen und desto hoeher die Drehzahl sein. Ein starkes braucht nur ein Antippen. In der Luft braucht jeder neue Schwung seine Zeit
func _sauber() -> float:
	if wh_modus: return 1.0                                                      # der Fahrer kuppelt selbst, der kann das
	var s := smoothstep(0.45, 1.10, kraft); var t := lerpf(SCHN_LANG, SCHN_KURZ, s); if not wf.contact: t = maxf(t, SCHN_LUFT)
	return smoothstep(t * 0.35, t, motor._zug_t) * lerpf(smoothstep(0.55, 0.82, motor.knall_n), 1.0, s)

## Was ein Schnalzen in dieser Uebersetzung (g) bei dieser Raddrehzahl (rad) mit so viel Schwung in der Kurbelwelle (e, Joule) bringt: x = Drehbeschleunigung des Mopeds (rad/s2), y = wie lange (s). x * y = so schnell steigt es danach
func _schwung(g: float, rad: float, e: float, _fl: Vector3) -> Vector2:
	var ww := maxf(rad, 0.0) * g; var dw := sqrt(ww * ww + 2.0 * e / maxf(motor._j * Motor.FREI_X, 1e-5)) - ww      # so viel dreht die Kurbelwelle zu schnell
	var r := _x - wr.cp; var ht := maxf(r.y, 0.05); var d := r.dot(_fl); var Ic := I.x + M * (d * d + ht * ht); var k_ := motor._eta / wr.R * g
	var mo := motor.nm_peak * motor.gut; var haelt := maxf(motor._kup, mo * 1.25)       # so viel Moment gibt die Kupplung weiter, solange sie rutscht
	var zug := minf(haelt * k_, clampf(wr.mu, 0.3, 1.15) * M * G) - mo * k_ / Motor.hochdrehen(p, g, M)      # mehr als der Reifen traegt, geht nicht. So viel kommt zum Zug des Motors dazu, den _wheelie() schon rechnet
	return Vector2(maxf(zug, 0.0) * ht / Ic * float(p.schnalz), minf(motor._j * dw * k_ / maxf(zug, 1.0), POPP_T))

## Umschalt antippen = Wheelie-Modus an oder aus, bei jedem Zweirad gleich. Geschaltet wird beim Loslassen: Halten ist beim Benziner die Kupplung von Hand, Umschalt + S der Stoppie, beides schaltet ihn nie
func _modus(dt: float) -> void:
	_schn_t += dt; if wf.contact and not st.airborne: _schn_vorn = true
	if _schn_vorn and _schn_t > SCHN_RUHE: _schn = 0
	_greif = 0.0 if motor.gezogen() and not strom else move_toward(_greif, 1.0, dt / (0.35 if _schn > 1 else 0.05))
	if _heiss_k > 0.0: _heiss_k = maxf(0.0, _heiss_k - dt * (0.03 if _schn_t < 2.0 else 0.17)); motor.rutscht = smoothstep(0.75, 1.25, _heiss_k)
	if not antippen: _modus_alt = _clutch > 0.5; wh_modus = false; return          # Benziner: Umschalt ist die Kupplung, sonst nichts
	var zu := _clutch > 0.5
	if zu:
		if not _modus_alt: _tipp_t = 0.0; _tipp_ok = not _sto and not st.airborne
		_tipp_t += dt; if _brake > 0.3 or _sto or _tipp_t >= TIPP_T or motor.shifting > 0.0 and not motor.auto: _tipp_ok = false      # wer beim Schalten kuppelt, meint den Modus nicht
	elif _modus_alt and _tipp_ok: modus_schalten(not wh_modus)
	_modus_alt = zu; if _sto or st.crashed: wh_modus = false
	if strom: motor.modus = wh_modus
func modus_schalten(an: bool) -> void:
	if an == wh_modus: return
	wh_modus = an; _wh_s = 0.0; _wm_t = 0.0; _wm_hoch = 0.0; _wm_zieh = -1.0; _wm_pause = 0.0; _wm_leer = 0.0
	if an and strom: motor.spann_t = 0.9
	elif not an and _wh == 1: _wh_auf = -1.0                                       # runter, ohne S

## Wheelie-Modus beim Benziner: W genuegt. Der Fahrer zieht die Kupplung, dreht hoch, laesst schnalzen und lehnt sich zurueck. Wie hoch es geht, entscheiden nur Motor und Gewicht (_knall, _wheelie).
## Reicht es nur zum Hopser, kommt nach WM_PAUSE der naechste, solange W gehalten wird. Ist sie dafuer gerade ein bisschen zu schnell geworden, laesst er kurz rollen (_wm_gas = 0). Rueckgabe: Kupplungshebel 0..1
func _selbst_kuppeln(dt: float, fl: Vector3) -> float:
	_wm_gas = 1.0; if _wh > 0 and _wh_kup: _wm_serie = true
	var stark: bool = motor.vario and kraft * motor.boost * Motor.zurueck(p, M, com0.z) >= Motor.GAS_REICHT      # Roller, der sie mit Gas allein hebt: aus dem Stand erst, wenn er im Drehzahlband ist (rund 30 km/h). Bis dahin einfach Vollgas, jeder Zupfer kostet nur Schwung
	if motor.vario and wh_modus:                                                    # Roller: einmal antippen = einmal hochziehen
		if _gas > 0.5: _wm_t += dt
		_wm_hoch = maxf(_wm_hoch, st.pitch if _wh > 0 else 0.0); if _wh == 0 and (_wm_hoch > (0.18 if stark else 0.05) or _wm_t > (5.0 if stark else 2.5)): modus_schalten(false)
	if _wh > 0 or not wh_modus: _wm_zieh = -1.0; _wm_pause = WM_PAUSE if _wh > 0 and _gas > 0.5 else 0.0; return 0.0
	if stark: return 0.0
	if _gas < 0.5: _wm_pause = 0.0; _wm_serie = false
	if _wm_zieh >= 0.0:
		_wm_zieh += dt
		if _gas < 0.5 or _brake > 0.2 or not wr.contact or absf(st.lean) > 0.45: _wm_zieh = -1.0; _wm_pause = 0.3; return 0.0      # doch nicht
		if _wm_zieh > 0.12 and motor.w > _wm_oben() or _wm_zieh > WM_ZIEH: _wm_zieh = -1.0; _wm_pause = 1.2; return 0.0      # loslassen: schnalzt
		return 1.0
	_wm_pause -= dt; var rollt := _wm_serie and not motor.vario and _gas > 0.5 and st.speed > 1.5 and _bringt(wr.w, fl) < WM_GUT and _bringt(wr.w * 0.55, fl) >= WM_GUT; if rollt: _wm_gas = 0.0; wr.tb = maxf(wr.tb, float(p.bremse_h) * 0.32)      # Gas weg und hinten leicht gebremst, dann lohnt es sich wieder. Nie beim Roller: der hat nur den einen Zug je Antippen
	if _wm_pause > 0.0 or rollt or _gas < 0.6 or _brake > 0.05 or _clutch > 0.1 or motor.gear < 1 or motor.aus or motor.tot or motor.ab or motor.shifting > 0.0 or not wf.contact or not wr.contact or st.airborne or absf(st.lean) > 0.30 or st.speed < -0.5 or _hand > 0.1 or _f_hebel <= 0.0: return 0.0
	var r := _x - wr.cp; var ht := maxf(r.y, 0.05); var d := r.dot(fl); var Ic := I.x + M * (d * d + ht * ht); var fuss := M * G * d / Ic; var am: float = motor.zug_hebt(wr.w) / Motor.hochdrehen(p, motor.gears[motor.gear], M) * ht / Ic
	if kraft * Motor.zurueck(p, M, com0.z) >= Motor.GAS_REICHT and am + Motor.FAHRER * Motor.KOERPER * G / Ic > fuss * 1.25: return 0.0                       # so stark, dass Gas allein sie zuegig hebt (_wheelie): dann braucht es keine Kupplung
	if _bringt(wr.w, fl) < WM_LOHNT:                                                       # bringt hier nichts: zu schwach, gedrosselt oder schon zu schnell
		_wm_pause = 0.25; _wm_leer += 0.25; var kann := _bringt(2.0, fl) >= WM_GUT
		if kann and _wm_leer > 1.4:
			_wm_leer = -60.0; var rad := wr.w
			while rad > 2.0 and _bringt(rad, fl) < WM_GUT: rad *= 0.95
			_hinweis("modus_schnell", 2, "Zu schnell dafür", "Unter %d km/h kommt sie vorn hoch. %s hilft." % [ceili(rad * wr.R * 3.6 / 5.0) * 5, "Mehr Kraft" if motor.vario else "Mehr Kraft oder ein kürzeres Ritzel"])
		elif not kann and _wm_leer > 0.7: _wm_leer = -60.0; _hinweis("modus_schwach", 1, "Dafür fehlt ihr die Kraft", "Vorn wird sie nur leicht. Mit stärkeren Teilen aus der Werkstatt kommt das Vorderrad hoch." if float(p.schnalz) > 0.0 else "Sie ist gedrosselt. Erst wenn die Drossel raus ist, kommt das Vorderrad hoch.")
		return 0.0
	_wm_zieh = 0.0; return 1.0
func _wm_oben() -> float: return minf(motor._nmax * WM_DREHT, float(p.n_ein) * 0.115 if motor.vario else 9e9)      # so hoch dreht er sie (rad/s). Roller: hoeher geht es nicht, dann packen die Backen
## So schnell steigt sie nach dem Schnalzen (rad/s), wenn das Hinterrad mit rad dreht und der Fahrer vorher ganz hochdreht
func _bringt(rad: float, fl: Vector3) -> float:
	var g := motor.gears[motor.gang_dafuer(rad) if motor.auto and not motor.vario else motor.gear]; var oben := _wm_oben(); var sl := _schwung(g, rad, 0.5 * motor._j * Motor.FREI_X * maxf(oben * oben - rad * g * rad * g, 0.0), fl); return sl.x * sl.y

## Vorderrad oben. Umgekehrtes Pendel um das Hinterrad: Zug hebt, Schwerkraft zieht vor dem Kipppunkt nach vorn und dahinter nach hinten. Es gibt keinen Winkel, auf den etwas regelt.
## _wh 1 = frei: der Spieler balanciert mit W und S. _wh 2 = nur vom Gas hochgekommen, der Fahrer liegt vorn drauf und faengt es (bei "Echt" nie). Gibt das Gas fuer den Motor zurueck.
func _wheelie(dt: float, q: float, fl: Vector3, gas: float, rear: bool) -> float:
	var X := _B.x; var A := assist; var th := st.pitch; var echt := A < 0.15; var leicht := A > 0.85; var art := 1 if leicht else (2 if echt else 0)
	var brems := maxf(_brake, _hand); _wbr = move_toward(_wbr, brems, dt * (1.0 / WH_BREMS_T if brems > _wbr else 9.0)); _wgas = move_toward(_wgas, gas if brems < 0.3 else 0.0, dt / WH_GAS_T)
	var vorn := _lean_z < -0.25 and _wh != 2 and not _sto
	if not rear and (_wh == 0 or _air_t > (SC_LUFT if scrape else 0.5 if huepfer else WH_LUFT)): _wh = 0; return gas              # abgehoben: Wheelie vorbei, _air() richtet zur Landung aus
	var r := _x - (wr.cp if rear else _x + _B * (wr.hub + wr.ax * wr.s - com) - Vector3.UP * wr.R); r -= X * X.dot(r); var d := r.dot(fl); var ht := maxf(r.y, 0.05); pitch_bal = atan2(d, ht); var Ic := I.x + M * (d * d + ht * ht)
	var gr := M * G * d / Ic; var Fs: float = motor.zug_hebt(wr.w) / Motor.hochdrehen(p, motor.gears[motor.gear], M); var am := Fs * ht / Ic; var koerper := Motor.FAHRER * Motor.KOERPER * G / Ic * (1.0 - clampf(_lean_z, 0.0, 1.0))                # Schwerkraft (+ = zieht nach vorn runter) und voller Zug, beides als Drehbeschleunigung
	if _wh == 0:
		_wh_auf = 0.0; _wh_kup = false; _vorn_t = 0.0
		var will := wh_modus or _held; var frei := will or echt and gas_hebt or not motor.auto and _clutch > 0.5
		if not gas_hebt and not frei and not motor.gezogen() and am > 1.0: gas = minf(gas, (1.0 if echt else 1.4) * maxf(gr, 0.0) / am)      # nur mit Shift: er nimmt so viel Gas weg, dass das Vorderrad gerade unten bleibt
		var steil := maxf(float(p.radstand) * 0.5 - com0.z, 0.2); steil /= maxf(steil + com0.y * clampf(ground_n.dot(fl), -0.4, 0.4), 0.05)      # am Berg liegt mehr Gewicht hinten, da hebt es leichter
		var reicht := wh_modus and strom != null or echt and gas_hebt or kraft * motor.boost * steil * (Motor.zurueck(p, M, com0.z) if will else 1.0) >= (Motor.GAS_REICHT if will or strom else Motor.GAS_ALLEIN) and (will or strom != null or motor.gear < 2)      # Benziner ohne Kupplung: nur sehr starke, nur im ersten Gang. Dieselbe Rechnung und Grenze wie Pruefstand und Werkstatt (dyno.gd wheelie_stufe). Nicht das Wippen der Federn entscheidet
		if not reicht and wf.contact and gas > 0.4 and not motor.gezogen() and motor.seit_knall > 0.45: gas = minf(gas, 0.94 * maxf(gr, 0.0) * Ic / ht / maxf(motor.schub(wr.w, M), 60.0))      # reicht fast: vorn wird sie ganz leicht, und er gibt genau so viel weiter, dass sie unten bleibt. Sonst huepft die Nase
		var g_ := maxf(_wgas, gas); if (gas_hebt or frei) and reicht and g_ > 0.4 and not vorn and not motor.gezogen() and st.speed > -0.5 and wf.cn.y > 0.5 and (am * g_ + (koerper if will else 0.0)) > gr * 1.02 and absf(st.lean) < 0.45:
			_wh = 1 if frei else 2; _wh_t = 0.0; _unruhe = 0.0; _wh_kup = wh_modus
		else:
			if _front_t <= 0.0: return gas
			# Vorderrad schwebt ohne Wheelie (Buckel, Landung): ruhig zurueck auf die Strasse
			if A > 0.15: gas *= clampf((0.16 - th - q * 0.2) / 0.12, 0.12, 1.0)
			_T -= X * ((60.0 + 170.0 * A) * q * clampf(_front_t * 10.0, 0.0, 1.0)); if vorn: _T -= X * (110.0 * -_lean_z)
			if _air_ago < 0.8: _T -= X * (320.0 * A * clampf(0.6 - pitch_bal, 0.0, 0.8))      # nach Spruengen drueckt der Fahrer vorn runter
			return gas
	_wh_t += dt; _vorn_t = _vorn_t + dt if wf.contact else 0.0; am *= _greif      # gezogene Kupplung treibt nichts, und nach mehrfachem Schnalzen packt sie erst nach und nach
	if _wh == 2 and (wh_modus or _held): _wh = 1; _wh_kup = wh_modus                 # jetzt will er balancieren
	var a := 0.0; var zug := 0.0; var x := -pitch_bal                              # x = rad hinter dem Kipppunkt
	if _wh == 2:
		var ls := smoothstep(0.1, 0.5, absf(lenk.hand)); var lenkt := 1.0 - 0.75 * ls      # in der Kurve lehnt er sich ganz nach vorn: das Rad kommt zuegig herunter
		var D := FANG_D * (lerpf(0.4, 1.0, smoothstep(0.15, 0.42, th)) if q > 0.0 else 1.0)      # hoch geht es flott, oben wird es ruhig
		zug = am * _wgas * lenkt; a = zug - gr - WH_BREMS * _wbr - D * q - (WH_AB * (1.0 - _wgas) if not vorn else 4.0)
		if th > FANG_AB: a -= FANG_K * lerpf(FANG_W, 1.0, smoothstep(1.0, 1.8, kraft)) * (th - FANG_AB) * (1.25 if leicht else 1.0)      # je staerker, desto mehr stemmt er sich dagegen
		a -= FANG_V * maxf(smoothstep(12.0, 18.0, st.speed), ls)                       # ueber etwa 60 km/h und beim Lenken legt er sich ganz nach vorn: das Rad bleibt unten, sie laesst sich lenken
		if (wf.contact and a <= 0.0 and _wh_t > 0.35 or _vorn_t > 0.45) and am * _wgas < gr or not gas_hebt and wf.contact: _wh = 0; return gas
	else:
		var stark := smoothstep(0.75, 1.25, kraft) * smoothstep(1.0, 4.0, _wh_t) * (1.0 - smoothstep(0.05, 0.18, absf(st.lean)))      # sehr viel Kraft: nach dem Hochkommen wird es immer zappeliger (geradeaus, Lenken ist schon schwer genug)
		var nah := 0.0 if echt else (1.0 - smoothstep(WH_NAH, WH_FERN, absf(x))) * (1.0 - WH_NERVOES * stark); var oben := smoothstep(-0.50, -0.22, x)
		if wh_modus and _brake > 0.5 and x < 0.0:                                    # S halten: runter, Modus aus. Tippen zaehlt nicht zusammen
			_wh_s += dt
			if _wh_s > 0.45: wh_modus = false
		elif _brake < 0.1: _wh_s = 0.0
		var zieht := koerper * (1.0 - oben) * float(wh_modus or _held or _wh_kup and _wh_t < 0.9)      # zurueckgelehnt: der Koerper wandert hoechstens 15 cm nach hinten (engine.gd KOERPER). Beim Schnalzen kurz von selbst
		var last := minf(lerpf(WH_LAST, WH_LAST_R, smoothstep(0.50, 0.75, kraft)), WH_AB + 0.6 * am) * oben; var auf := (lerpf(WH_AUF_TIEF, WH_AUF, oben) if not echt else 7.0)
		zug = minf(am + zieht, maxf(gr, 0.0) + last + auf) * _wgas
		var tief := smoothstep(0.02, 0.30, x); if x > 0.0: gr = maxf(gr, -float(WH_TIEF[art]) * (0.35 if q < -0.2 and _wgas < 0.3 and not echt else 1.0)); zug += WH_GAS_TIEF * tief * _wgas * (0.45 if leicht else 1.0)
		a = zug - gr - last * _wgas - WH_AB * oben * (1.0 - _wgas) * (1.0 - tief if x > 0.0 else 0.6)
		a -= (WH_D * (0.5 if echt else 1.0) + WH_D_NAH * (1.5 if leicht else 1.0) * nah + (WH_D_AB if q < 0.0 and _wbr < 0.2 and not echt else 0.0)) * q
		_unruhe += -_unruhe * dt * 2.5 + (0.4 if leicht else 1.0) * WH_UNRUHE * sqrt(5.0 * dt) * _rng.randfn(); a += _unruhe * oben * smoothstep(1.0, 5.0, st.speed)
		a -= WH_BREMS * (1.0 + tief) * _wbr; if vorn: a -= 3.0
		if motor.gezogen() and not strom: a -= WH_LEER * minf(_front_t * 8.0, 1.0)      # nichts schiebt mehr: das Vorderrad sinkt sofort
		if _wh_auf < 0.0: a -= 5.0 * minf(_wh_t * 4.0, 1.0)
		if st.speed < 1.2 and th > 0.1: a -= 3.0 * (1.2 - maxf(st.speed, 0.0)) * (1.0 - smoothstep(0.0, 0.3, x))      # im Stand traegt es nicht
		if st.speed < 1.3 and x > 0.0 and _wgas < 0.3: a -= 3.0
		if _popp_t > 0.0: a += _popp; _popp_t -= dt
		if _vorn_t > 0.12 and _popp_t <= 0.0 and th < 0.10 and a <= 0.0 or _vorn_t > 0.35 and th < 0.06 or _wh_t > 1.0 and th < 0.13 and st.speed < 1.2: _wh = 0; return gas      # unten, oder sie steht fast und kommt nicht mehr hoch
		if x > 0.0: a -= UE_BREMS * maxf(q - float(UE_KIPPT[art]) * lerpf(1.6, 1.0, tief), 0.0) * smoothstep(0.0, 0.12, x)      # hinter dem Kipppunkt haengt er sich nach vorn an den Lenker: sie kippt nur gemaechlich weiter, auch mit Vollgas
		if x > -0.05 and q < 0.0: a += UE_BREMS * maxf(-q - (0.75 + UE_HOLT * minf(maxf(x, 0.0), 0.7)), 0.0) * smoothstep(-0.05, 0.05, x)      # und mit S kommt sie so ruhig zurueck, dass man sie am Kipppunkt wieder fangen kann
		a = _kratzen(dt, a, th, q, x, fl, brems, art); if st.crashed: return 0.0
	if not rear and not scrape: a = -6.0 * q                                                     # Hinterrad huepft: nichts schiebt, also dreht auch nichts weiter
	a = clampf(a, -48.0, 48.0)
	_pendel = not (wf.contact and a < 0.0 and q > -0.5)                            # Vorderrad steht noch und bleibt stehen: dann rechnen Raeder und Federn selbst. (Als Kreisbogen gerechnet schoebe der Druck das Moped nach vorn)
	if _pendel:
		_T += X * (I.x * a); if rear: _F += (X.cross(r) * a - r * (q * q)) * M      # dreht um das Hinterrad: der Schwerpunkt laeuft auf dem Kreisbogen mit, die Federn merken nichts
	if _wh == 2: return gas
	var berg := M * G * clampf(-ground_n.dot(fl), 0.0, 0.35) * _wgas                 # was der Berg braucht, kommt dazu, sonst bliebe sie am Hang fast stehen
	if scrape:                                                                      # W haelt das Tempo gegen das kratzende Heck, ohne W bremst nur das Heck, nicht auch noch der Motor
		var zv := maxf(motor.zug_voll(wr.w), 60.0); var mb := Motor.friction(p, motor.rpm()) * 1.25 * motor.gears[motor.gear] / wr.R if not strom and not motor.vario else 0.0      # der Roller rollt frei, da gibt es nichts auszugleichen
		return clampf(((M * G * SC_REIB * 1.1 + M * 1.2 + berg) * _wgas + mb) / (zv + mb), 0.0, 1.0)
	var hopser := 1.0 - smoothstep(0.24, 0.42, th)                                   # vorn nur eine Handbreit frei: da schiebt der Motor voll weiter, ein kleiner Hopser soll nicht das halbe Tempo kosten
	return clampf((minf(zug * Ic / ht, lerpf(WH_SCHUB, 900.0, hopser) if not echt else 900.0) + berg) / maxf(motor.zug_voll(wr.w), 60.0), 0.10 * _wgas, 1.0) if _wgas > 0.0 else 0.0

## SCRAPE UND WEITER: ueber den Kipppunkt hinaus setzt das Heck auf (heck.th) und kratzt ueber den Asphalt. Von da an kippt sie nicht mehr von allein: Mit W steigt sie langsam weiter ueber das Heck, auch ueber 90 Grad, das Hinterrad hebt dabei ab (heck.heb).
## Ohne W sinkt sie aufs Heck zurueck, S antippen holt ein Stueck, S halten holt sie ganz nach vorn in den Wheelie. Nach hinten faellt nur, wer W haelt, bis UE_WEG erreicht ist (Leicht: nie), oder quer in den Boden geht. Gibt die Drehbeschleunigung zurueck
func _kratzen(dt: float, a: float, th: float, q: float, x: float, fl: Vector3, brems: float, art: int) -> float:
	var e := th - heck.th; var war := scrape; _sc_aus += dt; _sc_ab = maxf(0.0, _sc_ab - dt); var v := absf(st.speed); var s := brems > 0.3 or v < 1.3 and _wgas < 0.3      # fast im Stand: Fuesse runter, sie kommt von allein nach vorn
	var hol := 0.9 + UE_HOLT * minf(maxf(x, 0.0), 0.8)                             # S: von weit hinten zuegig, nah am Kipppunkt ruhig
	scrape = e > -0.005 or war and e > -0.05
	if scrape and s and not _sc_s: _sc_ab = 0.16                                    # S angetippt: ein Ruck am Lenker
	_sc_s = s; var u := -hol
	if _sc_ab > 0.0 and e < 0.0: a = minf(a, (u - q) * SC_K_S)
	var hb := heck.heb(th) if scrape else 0.0; _heb_v = move_toward(_heb_v, clampf((hb - wr.heb) * 14.0, -0.6, 0.35), dt * 4.0); wr.heb = clampf(wr.heb + _heb_v * dt, 0.0, 0.3)      # weich: ruckt es, springt das Hinterrad weg
	if not scrape: _sc_voll = maxf(0.0, _sc_voll - dt * 1.2); _sc_quer = 0.0; _sc_t = 0.0; return a
	var weich: bool = BODEN.get(wr.surf, BODEN.asphalt)[5] > 0; var grenz := deg_to_rad(float(UE_WEG[art]) - (UE_SCHWER * smoothstep(150.0, 230.0, M) if art != 1 else 0.0)); var rest := grenz - th
	if not war and _sc_aus > 0.25: var w := clampf((q - 1.0) / 1.7, 0.0, 1.0); rumble(0.35 + 0.4 * w); crash.shake(self, 0.10 + 0.25 * w)      # setzt auf
	_sc_aus = 0.0; _sc_t += dt; _sc_voll = clampf(e / maxf(grenz - heck.th, 0.1), 0.0, 1.0)
	if not (s or _sc_ab > 0.0):
		var g := smoothstep(0.25, 0.9, _wgas) * (1.0 - _wbr); var auf := (float(UE_STEIGT[0]) + float(UE_STEIGT[1]) * maxf(grenz - heck.th, 0.0)) * float(UE_ART[art]) * (1.0 + 1.2 * (1.0 - smoothstep(0.0, 0.22, rest)))
		u = lerpf(-minf(maxf(e, 0.0) * 4.0, UE_SINKT), auf, g)
		if weich: u += 0.25                                                         # das Heck graebt sich ein und zieht sie nach hinten
		if art == 2 and rest < 0.16: u = maxf(u, 0.25)                              # Echt: hier rettet nur noch S
		if art == 1: u = minf(u, rest * 4.0)
	a = lerpf(a, (u - q) * (SC_K_S if s or _sc_ab > 0.0 else SC_K), smoothstep(-0.02, 0.03, e))
	a += 5.0 * sin(_sc_t * 61.0) * smoothstep(1.0, 8.0, v)                         # der Asphalt ruettelt
	_sc_quer = maxf(0.0, _sc_quer + dt * (1.0 if absf(st.lean) > float(SC_QUER[art]) else -3.0))
	var reib := SC_REIB * (2.4 if weich else 0.8 if wr.surf == "metal" else 1.0) * minf(v, 1.0); _F -= fl * (M * G * reib * signf(st.speed)); if v > 2.0: rumble(0.16)
	if art == 1: return a
	if rest <= 0.0: _hinten_ueber(fl)
	elif _sc_quer > (0.5 if art == 0 else 0.2) and v > 2.0: crash.fall(self, clampf(v * 0.3, 1.5, 5.0), "rutscher")
	return a

## Zu weit: Ueberschlag nach hinten. Der Fahrer rutscht hinten runter, das Moped laeuft unter ihm weg und scheppert
func _hinten_ueber(fl: Vector3) -> void:
	_w += _B.x * 1.2; crash.fall(self, clampf(1.5 + absf(st.speed) * 0.28, 2.0, 7.0), "ueberschlag"); _v += fl * 0.6

## STOPPIE zum Selberhalten: ein Pendel um das Vorderrad, stark gedaempft. Umschalt + S hebt das Heck und laesst es weiter steigen, S loslassen: es sinkt langsam, W: es kommt zuegig herunter. Rund um den Kipppunkt schwebt es fast.
## Zu lange zu fest gebremst: ueber den Lenker (ST_WEG hinter dem Kipppunkt, bis dahin gut eine halbe Sekunde). Leicht: nie. Rueckgabe: Bremsmoment vorn, -1 = kein Stoppie
func _stoppie(dt: float, q: float, fl: Vector3, vf: float, phi: float, front: bool, rear: bool) -> float:
	var will := _brake > 0.5 and (_clutch > 0.5 or _sto)
	if not _sto:
		sto_bal = 1.0; if not will: _sto_zu = false
		if not will or _sto_zu or vf < ST_V or not front or not rear or absf(phi) > 0.40 or _wh > 0: return -1.0
		_sto = true; _sto_zu = true; _sto_t = 0.0
	_sto_t += dt; var art := 1 if assist > 0.85 else (2 if assist < 0.15 else 0)
	if not front and _front_t > 0.25: _sto = false; return -1.0
	if rear and _sto_t > 0.3 and (not will or vf < 1.5): _sto = false; return -1.0      # Heck ist wieder unten
	var X := _B.x; var r := _x - (wf.cp if front else _x + _B * (wf.hub + wf.ax * wf.s - com) - Vector3.UP * wf.R); r -= X * X.dot(r); var ht := maxf(r.y, 0.05); sto_bal = atan2(-r.dot(fl), ht)
	var x := -sto_bal; var oben := smoothstep(-0.55, -ST_ZONE, x); var u := 0.0          # x = rad hinter dem Kipppunkt, u = so schnell soll das Heck steigen
	if _gas > 0.3: u = -ST_AB
	elif will and vf > 2.2: u = lerpf(ST_HOCH, ST_OBEN + 0.5 * maxf(x, 0.0), oben) if art != 1 else minf(lerpf(ST_HOCH, ST_OBEN, oben), maxf(-0.03 - x, -0.2) * 3.0)
	else: u = -(ST_SINKT * (1.5 if art == 2 else 1.0) + 1.5 * maxf(-x - ST_ZONE, 0.0) + 0.9 * (1.0 - smoothstep(1.5, 4.0, vf)))
	if art == 2 and x > 0.10 and _gas < 0.3: u = maxf(u, 0.8 * (x - 0.10))               # Echt: dahinter hilft nur noch W
	if not will and st.pitch > -0.35: u = maxf(u, -0.25 + 2.2 * minf(st.pitch, 0.0))      # setzt weich auf
	var auf := minf(_sto_t * 6.0, 1.0); var a := clampf(-(u + q) * ST_K, -14.0, 14.0) * auf      # + = Nase hoch
	if x > float(ST_WEG[art]): crash.fall(self, clampf(1.5 + vf * 0.30, 2.0, 6.0), "lenker"); return 0.0
	if x > 0.16: rumble(0.25 + x)
	_pendel = front; if front: _T += X * (I.x * a); _F += (X.cross(r) * a - r * (q * q)) * M      # dreht um das Vorderrad: der Schwerpunkt laeuft auf dem Kreisbogen mit
	var br := lerpf(ST_A[0], ST_A[1], oben) if will else ST_A[2]
	return minf(M * br * auf, 0.94 * wf.mu * maxf(wf.Nf, 300.0)) * wf.R

## So schnell dreht sich das Moped bei voll gedrueckter Taste (rad/s): enger Kreis im Schritttempo, darueber begrenzt die Querbeschleunigung.
## mug = Haftung (1,12 = trockene Strasse mit Serienreifen; nass, Pflaster, Wiese und Schotter weniger), ein = auf einem Rad, eng = Bremse zieht die Linie enger
func _gier_max(v: float, mug: float, ein: float, eng := 0.0, stufe := "V") -> float:
	var ay := float(lenk.art[stufe]) * lerpf(1.0, KURVE_SCHNELL, smoothstep(15.5, 26.0, v)) * pow(clampf(mug / 1.12, 0.2, 1.5), 0.8)
	ay = G * tan(clampf(atan(ay / G) + 0.5 * float(p.schraeg) - _f_schraeg, 0.12, 1.15))
	ay = minf(ay, lerpf(ay, EINRAD_AY, ein))
	var r0 := float(lenk.art.R) * (1.0 if stufe == "V" else 1.25) / clampf(minf(float(p.wendig), lerpf(1.12, 1.0, lenk.stark)), 0.85, 1.12) * (1.0 + 0.6 * ein)
	return minf(v * Lenkung.kurve(v, ay, r0) * lerpf(1.0, ENGER, eng), lerpf(DREH_MAX, EINRAD_DREH, ein))

## Auf einem Rad gilt nicht das Lenkgesetz aus lenkung.gd: der Fahrer legt sich mit dem ganzen Moped langsam hinein und wieder heraus, auch wenn er die Taste nur antippt oder schnell wechselt. Rueckgabe -1..1
func _einrad(s: float, dt: float) -> float:
	if _einr <= 0.0: _ein_s = s; _ein_d = 0.0; return s
	_ein_d += ((lenk.hand - _ein_s) * EINRAD_W - 2.0 * _ein_d) * EINRAD_W * dt; _ein_s += _ein_d * dt; return lerpf(s, _ein_s, _einr)

## Lenken: Wunsch nach Kurve -> die Nase dreht -> das Moped legt sich dahinter (lenkung.gd; beides fuehrt die Kernschleife), dazu der Lenker fuer das Vorderrad und der Kurs
func _lenken(dt: float, X: Vector3, fl: Vector3, vf: float, phi: float, front: bool, rear: bool) -> void:
	_ein_v = vf if _einr <= 0.0 else _ein_v + (vf - _ein_v) * (1.0 - exp(-dt * 5.0)); vf = lerpf(vf, _ein_v, _einr)      # auf einem Rad schwankt das Tempo mit dem Auf und Ab der Nase, die Lage soll das nicht mitmachen
	var v := absf(vf); var A := assist; var L: float = p.radstand; var s := clampf(_in_steer, -1.0, 1.0)
	var mug := minf(wf.mu if front else wr.mu, wr.mu if rear else wf.mu); var einrad := _einr      # auf einem Rad sanfter, mit weichem Uebergang. Hebt das Vorderrad nur ein paar Grad, lenkt es wie immer
	if _sto: einrad = 1.0
	elif front and rear or _wh == 2: einrad = 0.0                                    # nur vom Gas leicht geworden (kein Wheelie-Modus): das Hinterrad traegt die Kurve, der Fahrer drueckt vorn herunter
	elif front != rear: einrad = maxf(smoothstep(0.12, 0.34, absf(st.pitch)), _einr if _wh == 1 else 0.0)      # solange es ein Wheelie ist, bleibt es dabei: sonst legte sie sich beim Herunterkommen schlagartig weiter hin
	_einr = move_toward(_einr, einrad, dt * (3.5 if einrad > _einr else 2.2))
	s = _einrad(s, dt)
	_mug += (mug - _mug) * (1.0 - exp(-dt * 9.0)); _eng += ((_brake if not _sto and front else 0.0) - _eng) * (1.0 - exp(-dt * 10.0))      # neuer Boden, Bremse: die Linie aendert sich weich
	if _f_zieht != 0.0: s = clampf(s + _f_zieht * ZIEHEN * smoothstep(1.5, 6.0, v), -1.0, 1.0)      # verbogen: man muss gegenhalten
	var seite := fl.cross(Vector3.UP); var vq := _v.dot(seite) - _w.dot(fl) * maxf(_x.y - (wr.cp.y if rear else wf.cp.y), 0.0)      # Quertempo der Reifen, + = rechts
	var rmax := _gier_max(v, _mug, _einr, _eng); var eb := maxf(_eng, 0.0 if _sto or not front else _fbrake); if eb > 0.02: rmax = lerpf(rmax, minf(rmax, G * tan(minf(AUFRICHT * v, 1.2)) / maxf(v, 0.3)), eb)      # in der Kurve bis zum Stand bremsen: ruhig aufrichten statt hochschnappen
	_th_voll = atan(v * rmax / G); var rn := minf(_gier_max(v, _mug, _einr, _eng, "N"), rmax)
	if _up_t <= 0.0: lenk.gier = _rz; lenk.gier_d = 0.0; lenk.lage = _phi_t; lenk.lage_d = 0.0      # eben gelandet: aus der jetzigen Lage weiter
	# Blick auf die Strasse: nur auf zwei Raedern, in Fahrt, mit Fahrhilfe. Nie im Wheelie, Drift, Sturz oder nach einer Wand. Vom Gas nur vorn leicht (starke Mopeds, _wh 2) zaehlt noch als zwei Raeder: sonst verloere gerade die E Ride am Ausgang jeder Ecke die Hilfe
	var zwei := rear and (front and _wh == 0 or _wh == 2 and st.pitch < 0.20 and _einr < 0.05)
	var sehen := A > 0.2 and zwei and vf > 2.3 and not _sto and _hand < 0.05 and _drift <= 0.0 and crash.wand_t > 0.8 and _f_zieht == 0.0
	if sehen:
		blick.schau(Vector2(_x.x, _x.z), atan2(fl.x, -fl.z), v, dt)
		if absf(_in_steer) > 0.02: blick.biegt(Vector2(_x.x, _x.z), atan2(fl.x, -fl.z), lenk.gier, v, signf(_in_steer), dt)
		else: blick.ecke = false; blick.gegen = false
	else: blick.weg(dt)
	lenk.takt(dt, v, rmax, rn, _flott, _einr, blick if sehen else null)
	if _f_zieht != 0.0: lenk.gier = lerpf(lenk.gier, s * rmax, 1.0 - exp(-dt * 6.0))      # verbogen
	if _einr > 0.0: lenk.gier = lerpf(lenk.gier, rmax * tan(s * _th_voll) / tan(_th_voll) if _th_voll > 0.05 else s * rmax, _einr); lenk.gier_d *= 1.0 - _einr      # auf einem Rad fuehrt _einrad
	var bahn := lenk.gier * (1.0 if vf >= 0.0 else -1.0)
	var steh_z := 1.0 - smoothstep(0.5, 1.8, v) if front and rear and v < 1.8 and _hand < 0.1 else 0.0; _steh = move_toward(_steh, steh_z, dt * (5.0 if steh_z > _steh else 14.0)); var steh := _steh
	bahn *= smoothstep(ROLLT.x, ROLLT.y, v)                                     # im Stand dreht nur der Lenker, das Moped ruehrt sich nicht
	var soll := bahn
	# Drift und Donut: Handbremse + Lenken stellt das Heck quer, der Fahrer haelt den Winkel
	var h: float = lenk.hand; var donut := _hand > 0.4 and _gas > 0.25 and v < 6.0 and rear and absf(h) > 0.2; var quer := atan2(-vq, maxf(vf, 0.5)); var drift := false
	var schwenkt := _bo_an and front and rear                                       # Burnout mit W und S: das Heck wandert um das feste Vorderrad
	if donut: soll = h * 3.7; _kurs_ok = false
	elif schwenkt: _kurs_ok = false; _bo_dreh = move_toward(_bo_dreh, h * BO_DREH * smoothstep(1.0, 3.5, wr.slip), dt * 1.6); soll = _bo_dreh
	elif _hand > 0.3 and rear and vf > 3.0: drift = true; _drift = 0.5
	elif _drift > 0.0: _drift -= dt; drift = true
	if not schwenkt: _bo_dreh = 0.0
	if vf > 2.0 and not donut and not schwenkt:
		var kopf := atan2(fl.x, -fl.z); var kurs := kopf + atan2(vq, vf)              # Blickrichtung und Fahrtrichtung, + = rechts herum
		if not _kurs_ok: _kopf = kopf; _kurs = kurs; _kurs_ok = true
		if drift: soll = bahn + 4.5 * ((h * 0.78 if _hand > 0.3 else 0.0) - quer); _kopf = kopf; _kurs = kurs
		else:
			_frei_t = 0.0 if absf(s) > 0.02 else _frei_t + dt
			if _frei_t < 0.25: _kurs = kurs                                           # beim Lenken und kurz danach zaehlt nur die Blickrichtung
			var ab := wrapf(_kurs - kurs, -PI, PI); if absf(ab) > 0.12: _kurs = kurs + signf(ab) * 0.12
			if _frei_t >= 0.25: _kurs += bahn * dt                                      # der Blick dreht mit der Strasse: der Kurs, den sie haelt, auch
			_kopf += (bahn + clampf(ab * KURS_K * 0.6, -0.5, 0.5)) * dt                # Hang, Wind, Schlag: langsam so weit vorhalten, dass die Fahrtrichtung bleibt
			var e := wrapf(_kopf - kopf, -PI, PI); var eg := minf(0.05, 0.28 / maxf(v, 1.0)) if _frei_t < 0.25 else 0.12
			if absf(e) > eg: e = signf(e) * eg
			if _frei_t > 0.0 and _frei_t < 0.25: e *= exp(-dt * 7.0)              # losgelassen: gerade weiter, wohin es jetzt zeigt
			_kopf = kopf + e
			soll = bahn + KURS_K * e - (1.6 * quer if absf(quer) > 0.14 else 0.0)
	else: _kurs_ok = false
	_rz = clampf(soll, -4.5, 4.5) if donut or drift or schwenkt else clampf(soll, -maxf(rmax, 0.6), maxf(rmax, 0.6)) * smoothstep(0.08, 0.4, v)
	if crash.dreh != 0.0: var dw := clampf(crash.dreh * 12.0, -3.2, 3.2); crash.dreh = 0.0 if absf(crash.dreh) < 0.01 else crash.dreh - dw * dt; _rz = clampf(_rz + dw, -6.0, 6.0); _kopf += dw * dt      # Wand gestreift: an ihr entlang drehen
	# Schraeglage passt immer zur Kurve
	var z := atan(vf * bahn / G); z = (z - 0.15 * z * z * z) * (0.8 if drift else 1.0)      # ganz unten haengt sich der Fahrer daneben: das Moped selbst legt sich hoechstens rund 50 Grad
	if _einr > 0.0: z = clampf(z, -lerpf(1.1, 0.50, _einr), lerpf(1.1, 0.50, _einr))
	if donut: z = h * 0.42
	elif schwenkt: z = _bo_dreh * 0.10
	elif steh > 0.0: z += steh * -0.075 * clampf(1.0 - v * 1.6, 0.0, 1.0)            # im Stand: links auf dem Fuss
	var art := 1 if donut else (2 if drift else 0); var alt := _phi_t
	_phi_art = art; lenk.masse(dt, z, _flott * (1.0 + S_LANGSAM * (1.0 - smoothstep(3.0, 7.0, v))), _einr, 1.0 if art > 0 or _up_t < 0.3 else 0.0); lenk.leib(dt, v, rmax); _phi_t = lenk.lage
	if crash.wand_t < WAND_T: var g := _wand_roll() * dt; _phi_t = clampf(_phi_t, alt - g, alt + g); lenk.lage = _phi_t      # eben eine Wand gestreift: ruhig aufrichten. Schnappt es hoch, wirft es den Fahrer quer ueber die Strasse
	_phi_td = clampf((_phi_t - alt) / dt, -9.0, 9.0)
	_fuehrt = clampf(0.30 + _up_t * 4.0, 0.0, 1.0); _up_t += dt
	if A < 0.25 and not donut and not drift:                                       # ohne Fahrhilfe: wer in Schraeglage wegrutscht, liegt
		var weg := maxf(absf(wf.vs), absf(wr.vs)); _rutsch = clampf(_rutsch + dt * (4.0 if weg > 1.6 and absf(phi) > 0.35 else -6.0), 0.0, 1.0); _fuehrt *= 1.0 - _rutsch * (1.0 - A * 4.0)
	# Lenker: so weit eingeschlagen, dass das Vorderrad seinen Teil der Querkraft liefert. Langsam zaehlt nur der Kreis.
	if front:
		var ay := vf * (bahn if drift else _rz); var low := 1.0 - smoothstep(1.5, 4.5, v); var kin := 0.0
		if v < 0.8: kin = lerpf(h * 0.62, atan(L * bahn / 0.8 * (1.0 if vf >= 0.0 else -1.0)), v / 0.8)
		else: kin = atan(L * bahn / vf)
		var fyf := M * (ay - G * ground_n.dot(seite) * 0.0) * (_L2 - com.z) / L
		var qu := maxf(wf.quer * wf.qaid, 1.0); var y := clampf(fyf / maxf(wf.mu * qu * wf.Nf, 60.0), -0.93, 0.93); var rho := y / (1.0 + sqrt(1.0 - y * y))
		var tl := clampf(-_axf.dot(wf.cn), -0.9, 0.9)
		var ky := rho - CAMBER * tl / sqrt(1.0 - tl * tl) / (2.0 * wf.mu * qu) * clampf(v * 0.4, 0.0, 1.0)
		var fn := ground_n.cross(X); fn = fn.normalized() if fn.length_squared() > 0.01 else fl      # Radspur in der Strassenebene: am Gefaelle zeigt ein schraeges Rad sonst neben die Kurve
		var vc := wf.vel; var bw := atan2(vc.dot(fn.cross(ground_n)), maxf(absf(vc.dot(fn)), 1.0)) * signf(vf)
		var dyn := (bw + clampf(ky, -0.9, 0.9) * ALPHA_Q) * cos(phi) * 1.05
		_steer_t = lerpf(dyn, clampf(kin, -0.72, 0.72), low)
		if vf > 0.8 and v < 8.0 and not drift:                                         # Langsam und eng: genau rechnen, wie weit der Lenker am schraegen Lenkkopf stehen muss. Nur geschaetzt stand das Rad 2 bis 3 Grad zu weit, grub sich quer ein und bremste ein schwaches Moped beim Lenken fest
			var wi := lerpf(kin, bw, 0.9 * smoothstep(1.0, 2.4, v)) + clampf(ky, -0.9, 0.9) * ALPHA_Q; var zi := fn * cos(wi) + fn.cross(ground_n) * sin(wi); var kx := (_B * wf.ax).cross(X)
			_steer_t = lerpf(_steer_t, atan(X.dot(zi) / maxf(absf(kx.dot(zi)), 0.2)), smoothstep(0.8, 1.6, v) * (1.0 - smoothstep(5.0, 8.0, v)))
	else: _steer_t = lerpf(_steer_t, s * 0.12, 1.0 - exp(-dt * 8.0))
	if wf.eiert > 0.0 and front and v > 2.0: _steer_t += wf.eiert * FLATTERN * sin(wf.angle + 0.7) * smoothstep(2.0, 6.0, v)
	_steer_t = clampf(_steer_t, -0.78, 0.78)
	_steer = move_toward(lerpf(_steer, _steer_t, 1.0 - exp(-dt * 32.0)), _steer_t, dt * 0.6)

## Gang-Tasten. Am Pad beide auf einmal (Steuerkreuz: schnell von einer Seite zur anderen) = Automatik/Handschaltung umschalten.
## Auf der Tastatur gilt das nicht: Dort gibt es dafuer eine eigene Taste, und schnell hoch und wieder runter ist normales Schalten.
func _gangtaste(d: int) -> void:
	if strom: strom.schalten(self, d); return                                    # E Ride: Q/E = Fahrstufe
	if motor.vario: return                                                       # Roller: keine Gaenge
	var pad := _vom_pad("hoch" if d > 0 else "runter")
	if _modus_d == -d and _modus_t < KOMBI_T and pad and _modus_pad: motor.shifting = 0.0; motor.gear = _modus_g; motor.kratzt = 0.0; _modus_d = 0; _kratz_t = 0.0; _auto_t = 0.0; schaltmodus(); return
	_modus_d = d; _modus_t = 0.0; _modus_g = motor.gear; _modus_pad = pad
	if motor.auto: _auto_t = KOMBI_T + 0.02 if pad else 0.001; return            # Automatik an: die Tasten schalten nicht
	motor.shift(d)
	if motor.kratzt >= 1.0: rumble(0.35); _kratz_t = KOMBI_T + 0.02 if pad else 0.001      # am Pad erst abwarten, ob es die Kombination wird
func _kratz_hinweis(dt: float) -> void:
	if _auto_t > 0.0:
		_auto_t -= dt
		if _auto_t <= 0.0 and not _auto_gesagt and crash.mine(self): _auto_gesagt = true; _emit("toast", ["Automatik ist an", "Handschaltung: Einstellungen > Fahren", "info"])
	if _kratz_t <= 0.0: return
	_kratz_t -= dt
	if _kratz_t <= 0.0: _hinweis("gang", 3, "Kupplung ziehen", "Halte [%s], dann geht der Gang rein." % _taste("kupplung"))
## Wird die Aktion gerade am Gamepad gedrueckt?
func _vom_pad(a: String) -> bool:
	for e in InputMap.action_get_events(a):
		for g in 8:
			if e is InputEventJoypadButton and Input.is_joy_button_pressed(g, e.button_index): return true
			if e is InputEventJoypadMotion and Input.get_joy_axis(g, e.axis) * signf(e.axis_value) > 0.4: return true
	return false
## Echte Kupplung wird im Stand eingeschaltet (Menue oder Umschalten auf Hand): Leerlauf rein, sonst ginge der Motor sofort aus
func _echt_an(vorher: bool) -> void:
	if motor.elektro or motor.vario: return
	if vorher or not motor.echt or motor.auto or motor.gear == 0 or absf(st.speed) > 3.0 / 3.6 or st.airborne: return
	motor.shifting = 0.0; motor.gear = 0; _leer_pause = 0.0
func schaltmodus() -> void:
	if motor.elektro or motor.vario: return
	var vorher := motor.echt and not motor.auto; motor.auto = not motor.auto; _echt_an(vorher); var s: Variant = _game("settings")
	if s is Dictionary: s.auto_shift = motor.auto; get_node("/root/Game").save_settings()
	if motor.auto and motor.gear == 0: motor.gear = 1
	if motor.auto: _emit("toast", ["Automatik", "Das Moped schaltet für dich. [%s] wechselt zurück." % _taste("schaltmodus"), "info"])
	else: _emit("toast", ["Handschaltung", "[%s] hoch, [%s] runter%s." % [_taste("hoch"), _taste("runter"), ". Zieh dabei [%s]" % _taste("kupplung") if motor.echt else ""], "info"])
## Name der Taste auf dem Geraet, mit dem gerade Gas gegeben wird
func _taste(a: String) -> String:
	var pads := Input.get_connected_joypads(); var pad := pads.size() > 0 and absf(Input.get_joy_axis(pads[0], JOY_AXIS_TRIGGER_RIGHT)) > 0.2
	return Eingabe.label("runter", true) + " + " + Eingabe.label("hoch", true) if pad and a == "schaltmodus" else Eingabe.label(a, pad)
## Lernhinweis, hoechstens n-mal je Spielstand (Zaehler in Game.state.lern)
func _hinweis(id: String, n: int, titel: String, text: String) -> bool:
	var s: Variant = _game("state"); if not s is Dictionary or not crash.mine(self): return false
	if not s.get("lern") is Dictionary: s.lern = {}
	if int(s.lern.get(id, 0)) >= n: return false
	s.lern[id] = int(s.lern.get(id, 0)) + 1; _emit("toast", [titel, text, "info"]); return true

## Abgewuergt (nur echte Kupplung): Kupplung ziehen + Gas = kurzer Tritt auf den Kickstarter. Rollt es schnell genug, springt er auch so an.
func _anlassen(dt: float) -> void:
	if not motor.aus: _kick_t = 0.0; _still_t = 0.0; return
	if _still_t <= 0.0 and crash.mine(self): _emit("toast", ["Abgewürgt!", "Halte [%s] und gib Gas, dann springt er wieder an." % _taste("kupplung"), "warn"])
	_still_t += dt
	if _kick_t > 0.0:
		_kick_t -= dt
		if _kick_t <= 0.0: motor.antreten()
	elif _still_t > 0.35 and (motor.auto or not motor.echt or (_gas > 0.2 and (motor.gezogen() or motor.gear == 0))): _kick_t = 0.55
	elif motor.clutch_pos < 0.3 and motor.w > motor._idle * 1.1: motor.antreten()

## Gas im Leerlauf und nichts passiert -> sagen, wie der erste Gang reingeht
func _leerlauf(dt: float) -> void:
	_leer_pause = maxf(0.0, _leer_pause - dt)
	_leer_t = _leer_t + dt if motor.gear == 0 and motor.shifting <= 0.0 and _gas > 0.4 and not motor.gezogen() and not motor.aus and not st.airborne else 0.0
	if _leer_t < 0.9 or _leer_pause > 0.0 or not crash.mine(self): return
	_leer_pause = 9.0; _emit("toast", ["Leerlauf", ("Halte [%s] und drücke [%s] für den 1. Gang." % [_taste("kupplung"), _taste("hoch")]) if motor.echt and motor.hebel_da else "Drücke [%s] für den 1. Gang." % _taste("hoch"), "info"])

## Zu schwaches Moped, Gas und Gewicht gehalten, nichts passiert -> Kupplung erklaeren (hoechstens 3-mal, danach nie wieder)
func _lernen(dt: float) -> void:
	if strom: strom.lernen(self, dt); return
	_lern_pause = maxf(0.0, _lern_pause - dt)
	if _wh == 1 and _wh_kup: _hops = true
	elif _hops and _wh == 0:                                                     # wieder unten: war es zum dritten Mal nur ein Hopser?
		_hops = false; if kraft < 0.45 and _wh_t < 1.6: _hopser += 1
		if _hopser == 3: _hinweis("hopser", 2, "Mehr geht in Serie nicht", "Ein größerer Zylinder und eine kürzere Übersetzung halten das Vorderrad länger oben.")
	if st.wheelie:
		_lern_t = 0.0; var s: Variant = _game("state")
		if st.wheelie_art == "kupplung" and _front_t > 0.7 and _kann != "kupplung" and s is Dictionary and crash.mine(self):
			_kann = "kupplung"
			if not s.get("lern") is Dictionary: s.lern = {}
			s.lern.kupplung = 3
		return
	if _gas > 0.85 and _held and motor.seit_knall > 3.0 and motor.gear > 0 and kraft * Motor.zurueck(p, M, com0.z) < Motor.GAS_REICHT and st.speed > -0.5 and st.speed < 12.0 and wr.contact and st.pitch < 0.25: _lern_t += dt
	else: _lern_t = maxf(0.0, _lern_t - dt * 2.0)
	if _lern_t > 1.2 and _lern_pause <= 0.0:
		_lern_t = 0.0; _lern_pause = 25.0; var k := _taste("kupplung"); _hinweis("kupplung", 3, "Zu wenig Kraft", "Halte [%s], gib Gas und lass [%s] los." % [k, k] if float(p.schnalz) > 0.0 else "Gedrosselt hebt sie nicht. Erst muss die Drossel raus.")

## Taste "nitro": Nitro, Rakete, Strahltriebwerk (halten) oder Huepf-Zylinder (tippen). Der Turbo arbeitet von allein.
func _boost(dt: float, fwd: Vector3, boden: bool) -> void:
	var kick := _nitro and not _nitro_alt; _nitro_alt = _nitro
	var alt := boost; boost = motor.lader
	abblasen = move_toward(abblasen, 0.0, dt * 3.2)
	if _gas < _gas_alt - 0.02 and alt > 0.45 and _gas < 0.35 and abblasen < 0.05: abblasen = alt
	sprung = move_toward(sprung, 0.0, dt * 2.6)
	if float(p.sprung_v) > 0.0: _huepfen(dt, kick, boden); return
	var rocket := float(p.rakete_n) > 0.0; var jet := float(p.duese_n) > 0.0; var secs := float(p.rakete_s) if rocket else float(p.duese_s) if jet else float(p.nitro_s)
	var on := _nitro and secs > 0.0 and nitro_fill > 0.0 and not st.crashed and (klemmer <= 0.0 or rocket or jet)
	if on: nitro_fill = maxf(0.0, nitro_fill - dt / secs)
	elif secs > 0.0 and not _nitro: nitro_fill = minf(1.0, nitro_fill + dt / 28.0)
	if jet:                                                                       # Turbine: laeuft langsam hoch und schiebt beim Loslassen noch nach
		duese += ((1.0 if on else 0.0) - duese) * (1.0 - exp(-dt * 2.2 / (float(p.duese_an) if on else 1.1))); if duese < 0.004 and not on: duese = 0.0
		_nitro_f = duese; _F += fwd * float(p.duese_n) * duese * duese
	else:
		_nitro_f = move_toward(_nitro_f, 1.0 if on else 0.0, dt * 5.0)
		if rocket and _nitro_f > 0.0: _F += fwd * float(p.rakete_n) * _nitro_f
	st.nitro = _nitro_f; motor.boost = lerpf(1.0, float(p.nitro_x), _nitro_f)

## Druckluft-Zylinder: ein Drittel Vorrat je Sprung. Nach hinten lehnen = Nase hoch, nach vorn = Heck hoch, Lenken = seitlich versetzen.
func _huepfen(dt: float, kick: bool, boden: bool) -> void:
	if kick and boden and nitro_fill >= 0.32 and _hop <= 0.0 and not st.crashed:
		nitro_fill -= 0.333; _hop = SPRUNG_ZEIT; _hop_dreh = clampf(_lean_z, -1.0, 1.0); sprung = 1.0; spruenge += 1; rumble(0.7)
	elif boden and _hop <= 0.0: nitro_fill = minf(1.0, nitro_fill + dt / 15.0)
	st.nitro = sprung
	if _hop <= 0.0: return
	var k := minf(_hop, dt) / SPRUNG_ZEIT / dt; _hop -= dt; var A: Vector3 = (_B.y * 0.5 + Vector3.UP * 0.5).normalized()
	_F += A * (M * float(p.sprung_v) * k); _T += _B.x * (I.x * (0.75 * _hop_dreh + 0.12) * k)
	var seite := Vector3(-_B.z.z, 0, _B.z.x)                                       # rechts, waagrecht
	_F += seite * (M * 0.5 * lenk.hand * k)

## Motorwaerme in Grad (waerme.gd). Ein Burnout im Stand macht jeden Motor heiss, normales Fahren keinen. Mageres Gemisch, Fruehzuendung und scharfe Teile machen es schneller.
## Ist Schluss, klemmt der Kolben: Er bremst hart ueber den Antrieb, bis die Kupplung getrennt ist. Zieht der Spieler sie selbst, rollt das Moped einfach aus, sonst greift der Fahrer nach GREIF s hin.
## Dann muss er klemmer Sekunden abkuehlen und wird neu angetreten. E Ride: der Regler schaltet genauso lange ab, nichts blockiert. Was davon zurueckbleibt, entscheidet verschleiss.gd.
## Nur zum Testen abschaltbar (Game.settings.pannen = false). klemmen(sek) loest es von aussen aus.
func klemmen(sek := KLEMMT) -> void: _heiss_t = 0.0; _klemm_t = 0.0; _klemm_s = maxf(sek, 0.1); klemmer = maxf(klemmer, sek); rumble(0.8)
func _waerme(dt: float) -> void:
	var e: bool = motor.elektro; var meins := crash.mine(self)
	if klemmer > 0.0:
		klemmer -= dt; _klemm_t += dt; waerme.ruhe(dt, _klemm_s); motor.running = false; motor.bremst = 0.0 if e else FEST; motor.ab = e or _klemm_t > GREIF or absf(st.speed) < 0.6
		if klemmer <= 0.0: klemmer = 0.0; motor.running = true; motor.bremst = 0.0; motor.ab = float(_fak.get("antrieb", 1.0)) < 0.1; motor.aus = not e; _still_t = 0.01; _gewarnt = 0
		return
	var an: bool = motor.running and not motor.aus and not motor.tot; var lf := clampf(motor.load_f, 0.0, 1.2); waerme.heat = _heiss
	var bo: bool = _bo_an and wr.slip > 1.0 and an                                                                       # Burnout: so viel Hitze, dass es bei jedem Moped rund eine Minute reicht
	if e: waerme.takt(dt, waerme.BURNOUT[4] if bo else lf, absf(motor.watt()) / maxf(float(p.kw) * 1000.0, 1.0), st.speed, an, wet)
	else: waerme.takt(dt, waerme.bo_last if bo else lf * clampf(motor.w * 9.5492966 / maxf(motor.n_peak, 1.0), 0.0, 1.15) * (1.0 + 0.35 * _nitro_f * float(p.nitro_x > 1.0)), clampf(motor.w * 9.5492966 / maxf(float(p.n_max), 1.0), 0.0, 1.0), st.speed, an, wet)
	var s := waerme.stufe()
	if s > 0 and not _pannen: waerme.anteil = 0.86; s = 0                                                              # Online-Runde ohne Schaeden (und Pruefstaende): wird nie zu heiss
	if s >= 3 and (st.crashed or verschleiss == null or verschleiss.sperre): waerme.anteil = 0.985; s = 2                # Tutorial und Vorfuehrung: heiss ja, klemmen nein
	if s > 0: motor.gut = float(_fak.get("leistung", 1.0)) * waerme.leistung()
	elif _gewarnt > 0: motor.gut = float(_fak.get("leistung", 1.0))
	if s > _gewarnt:
		_gewarnt = s; if meins and s < 3: _emit("toast", [["", "%s wird heiß" % waerme.teil, "Gleich schaltet er ab!" if e else "Gleich klemmt der Kolben!"][s], ["", "Er nimmt schon Kraft weg. Fahr kurz locker, dann kühlt er ab." if e else "Geh vom Gas und roll ein Stück. Fahrtwind kühlt.", "Gas weg, sofort!" if e else "Gas weg oder Kupplung ziehen, sofort!"][s], "warn"])
	elif s == 0 and waerme.anteil < 0.86: _gewarnt = 0
	_heiss_t = _heiss_t + dt if s >= 3 else maxf(0.0, _heiss_t - dt * 2.0)
	if _heiss_t > 0.5:
		klemmen(verschleiss.klemm_s())
		if meins: _emit("toast", ["%s abgeschaltet" % waerme.teil if e else "Kolbenklemmer!", ("Zu heiß. Nach %d Sekunden geht es wieder." if e else "Zu heiß gefahren. Lass ihn %d Sekunden abkühlen, dann springt er wieder an.") % roundi(klemmer), "bad"])
## Moped steht und der Fahrer ist zu Fuss: verschleiss.gd laesst es hier weiter abkuehlen
func kuehlt(dt: float) -> void:
	if klemmer > 0.0: _waerme(dt)
	else: waerme.takt(dt, 0.0, 0.0, 0.0, false, wet)

## Flammen: beim Gaswegnehmen, Schalten und im Begrenzer knallt unverbranntes Gemisch im Auspuff
func _feuer(dt: float) -> void:
	flamme = maxf(0.0, flamme - dt * (5.0 + 7.0 * (1.0 - flamme)))
	var f: float = p.flammen; var n := motor.w * 9.5492966 / maxf(float(p.n_max), 1.0); var schalt := motor.shifting > 0.0
	if f > 0.0 and motor.running:
		if _gas_alt > 0.55 and _gas <= 0.55 and n > 0.45: _flam_t = 0.35 + 0.9 * n; _flam_n = 0.0
		if schalt and not _schalt_alt and _gas > 0.4 and n > 0.4: _flam_t = maxf(_flam_t, 0.12); _flam_n = 0.0
		if motor.limiter: _flam_t = maxf(_flam_t, 0.06)
		if _nitro_f > 0.3 and float(p.nitro_x) > 1.0: flamme = maxf(flamme, f * (0.55 + 0.25 * _frng.randf()) * _nitro_f)
		if _flam_t > 0.0:
			_flam_t -= dt; _flam_n -= dt
			if _flam_n <= 0.0: _flam_n = _frng.randf_range(0.05, 0.19); flamme = maxf(flamme, minf(1.0, f * _frng.randf_range(0.55, 1.05) * lerpf(0.7, 1.1, n)))
	else: _flam_t = 0.0
	_gas_alt = _gas; _schalt_alt = schalt

## SPRINGEN: Taste druecken = der Fahrer geht tief und drueckt in die Federn (_sp 1), loslassen = er drueckt sich ab (_sp 2), dann fliegen beide Raeder gleich hoch. Nur vom Boden aus und nur einmal je Tastendruck.
## Ueber eine Rampe kommt die Hoehe des Sprungs dazu, nicht sein ganzes Tempo (sonst floege man vier Meter hoch). Im Wheelie huepft nur das Hinterrad ein Stueck.
func _springen(dt: float, X: Vector3, phi: float, q: float, front: bool, rear: bool) -> void:
	var boden := front or rear; sprung_seit += dt; _sp_puffer = maxf(0.0, _sp_puffer - dt)
	if _sp_an and not _sp_alt: _sp_puffer = 0.14                                  # ganz kurz vor dem Aufsetzen gedrueckt zaehlt noch
	_sp_alt = _sp_an
	if _sp == 0 and boden:
		if huepfer: huepfer = false; _sp_pause = SP_PAUSE; _sp_weich = 0.20
		_sp_pause = maxf(0.0, _sp_pause - dt)
	if _sp_weich > 0.0:                                                           # Landung: die Beine nehmen den Schwung mit auf, sonst schluegen die Federn durch
		_sp_weich -= dt; var sinkt := -_v.dot(ground_n)
		if boden and sinkt > 0.25: _F += ground_n * (M * minf(SP_WEICH, sinkt / dt * 0.5))
	elif huepfer and not boden and (wf.hit or wr.hit) and _v.y < -1.6: _F += Vector3.UP * (M * (G + SP_FANG))      # die letzten Zentimeter: Beine und Federn sind ausgestreckt und fangen schon ab
	if huepfer and _sp_steht: _F -= Vector3(_v.x, 0.0, _v.z) * (M * 7.0)             # auf der Stelle gehuepft bleibt auf der Stelle
	if _sp == 0:
		st.hocke = move_toward(st.hocke, 0.0, dt * 5.0)
		if _sp_puffer > 0.0 and _sp_pause <= 0.0 and (front and rear or rear and _wh == 1) and not _sto and absf(phi) < 0.75 and _B.y.y > 0.5: _sp = 1; _sp_t = 0.0; _sp_puffer = 0.0; _sp_nick = st.pitch
	elif _sp == 1:
		_sp_t += dt; var voll := smoothstep(0.0, SP_LADEN, _sp_t)
		if _air_t > 0.10 or _sto or _sp_sperr: _sp = 0; return
		st.hocke = move_toward(st.hocke, lerpf(0.45, 1.0, voll), dt * 9.0)
		if boden and _wh != 1: _F -= ground_n * (M * G * 0.9 * voll)
		if _sp_an and _sp_t < SP_HALT or _sp_t < 0.07: return
		var hoch := lerpf(SP_H.x, SP_H.y, clampf((float(p.masse) - 85.0) / 63.0, 0.0, 1.0)); var h := lerpf(maxf(hoch * SP_TIPP, SP_KLEIN), hoch, voll) * clampf(1.0 - (absf(phi) - 0.30) * 1.0, 0.55, 1.0)
		if _wh == 1: h = minf(h, 0.13)
		_sp_steigt = maxf(_v.y - SP_RAMPE, 0.0); _sp_n = (ground_n + Vector3.UP).normalized(); _sp_v = (_v - ground_n * _v.dot(ground_n)).dot(_sp_n); _sp_h = h; _sp_weg = (wf.s + wr.s) * -0.5 if _wh != 1 else -wr.s
		_sp_steht = Vector2(_v.x, _v.z).length() < 0.8; _sp = 2; _sp_t = 0.0; _sp_phi = phi; spruenge += 1; huepfer = true; sprung_seit = 0.0; rumble(0.35); _ton("sprung_ab", -6.0 + 5.0 * voll, 1.0)
	else:
		_sp_t += dt; st.hocke = -1.0
		var v := _v.dot(_sp_n) - _sp_v; _sp_weg += v * dt                                  # so hoch waeren die Raeder schon, wenn die Federn ganz ausgezogen sind
		var soll := sqrt(_sp_steigt * _sp_steigt + 2.0 * G * maxf(_sp_h - _sp_weg, 0.01)) - _sp_steigt      # mit diesem Tempo kommt sie ab hier genau auf die Hoehe
		_F += _sp_n * (M * clampf((soll - v) / dt + G, 0.0, sqrt(2.0 * G * _sp_h) / SP_AB + G))
		if _wh != 1: _T += X * (I.x * clampf(-160.0 * (st.pitch - _sp_nick) - 22.0 * q, -90.0, 90.0))
		if v >= soll - 0.03 and not boden or _sp_t > SP_AB * 1.8: _sp = 0
func _ton(n: String, vol: float, pitch: float) -> void:
	var s := get_tree().get_first_node_in_group("sfx") if is_inside_tree() else null; if s and s.has_method("play"): s.play(n, global_position, vol, pitch)
## Ein Menue war offen: Die Leertaste, mit der man es schliesst, ist kein Sprung
func _notification(w: int) -> void: if w == NOTIFICATION_UNPAUSED: _sp_sperr = true

## In der Luft: Flips, Whips, Drehungen. Drehimpuls bleibt erhalten, der Fahrer kann nur begrenzt Moment aufbringen.
func _air(dt: float, X: Vector3, fl: Vector3, phi: float, _phid: float, q: float) -> void:
	if _air_t > 0.12: _up_t = 0.0; _kurs_ok = false; _phi_t = phi
	if _sto and _air_t > 0.2: _sto = false
	var A := assist; var P := clampf(_lean_z * 1.15, -1.0, 1.0)
	if _air_t < 0.05: return
	_land_k -= dt; _land_t -= dt
	if _land_k <= 0.0: _predict(); _land_k = 0.05
	if _wh > 0: _steer = move_toward(_steer, 0.0, dt * 3.0); return                 # Hinterrad huepft im Wheelie kurz: _wheelie fuehrt weiter, kein Salto
	var hoch := smoothstep(WHIP_AB.x, WHIP_AB.y, _air_t + minf(_land_t, 1.02)) if not huepfer or _air_t + _land_t >= 0.95 else 0.0      # so lange dauert der ganze Flug: nur ueber echte Rampen geht sie quer
	var sanft := huepfer and _air_t + _land_t < 0.95                              # selbst gesprungen: beide Raeder kommen gerade wieder auf, kein Salto, kein Querstellen
	if sanft: A = maxf(A, 0.85); P = 0.0
	P *= 1.0 - 0.8 * minf(sprung * 1.6, 1.0)                                      # Huepfer: erst hoch, dann drehen
	var Tq := 0.0; var fwd := -_B.z
	if absf(P) > 0.25: Tq = clampf(I.x * 7.0 * (P * FLIP_RATE - q), -FLIP_MOMENT, FLIP_MOMENT) if absf(q) < FLIP_RATE or signf(q) != signf(P) else 0.0
	else:
		Tq = -I.x * (0.25 + 0.9 * A) * q
		# Ausrichten zur Landung: Nase folgt der Flugbahn bzw. der Landeflaeche
		var nah := _land_t < 0.55 or sanft; var tn := _land_n if nah else Vector3.UP
		var tf := tn.cross(X) if nah else (_v.normalized() * 0.55 + fl * 0.8)
		tf -= X * X.dot(tf); tf = tf.normalized()
		var e := atan2(tf.dot(_B.y), tf.dot(fwd)) + (0.05 if _land_t < 0.55 and not sanft else 0.0)
		if absf(e) < 1.75: Tq += I.x * clampf(A * (34.0 * e - 9.0 * q), -30.0 * A - 3.0, 30.0 * A + 3.0)
	_T += X * Tq
	# Rollen/Gieren: X-Achse auf Ziel drehen. Lenken = Whip (Heck schwingt raus), mit Handbremse = volle Drehung
	# Der Fahrer drueckt sie weich herum und holt sie vor der Landung wieder gerade: so viel Weg bleibt bis zum Boden (heim). hand, nicht _in_steer: die ruhige Lenkung gilt am Boden
	var heim := WHIP_KLEIN * 0.6 + WHIP_TEMPO * maxf(_land_t - WHIP_HEIM, 0.0); var wz: float = clampf(lenk.hand * lerpf(WHIP_KLEIN, WHIP_GROSS, hoch), -heim, heim)
	_whip_v = move_toward(_whip_v, clampf((wz - _whip) * 7.0, -WHIP_TEMPO * 1.15, WHIP_TEMPO * 1.15), dt * 4.5); _whip = _whip + _whip_v * dt if not sanft else 0.0
	if not sanft and hoch > 0.5 and _hand > 0.4 and absf(lenk.hand) > 0.2:
		var r := -_w.y; _T -= Vector3.UP * clampf(I.y * 7.0 * (lenk.hand * 7.2 - r), -240.0, 240.0); _air_ref = atan2(-fl.x, -fl.z)
		_T += fl * clampf(I.z * (30.0 * (-phi) - 8.0 * _w.dot(fl)), -220.0, 220.0)
	else:
		var hv := Vector3(_v.x, 0, _v.z)
		if hv.length() > 3.0 and absf(_whip) < 0.05: _air_ref = lerp_angle(_air_ref, atan2(-hv.x, -hv.z), dt * (6.0 if sanft else 2.5) * A)
		var yaw := _air_ref - _whip * -0.95 * -1.0                                                       # Whip nach rechts: Nase nach rechts
		var xt := Vector3.RIGHT.rotated(Vector3.UP, yaw); var ft := Vector3.UP.cross(xt); xt = xt.rotated(ft, _whip * 0.95 if not sanft else _sp_phi * 0.7)
		var e := X.cross(xt); if X.dot(xt) < 0.0: e = e.normalized()
		var wz2 := _whip_x.cross(xt) / dt if _whip_x != Vector3.ZERO and not sanft else Vector3.ZERO; _whip_x = xt          # so schnell wandert das Ziel: ohne das hinkt sie 0,3 s hinterher und setzt noch schraeg auf
		var wp := _w - X * _w.dot(X) - wz2.limit_length(1.6); var k := 34.0 if absf(_whip) > 0.05 else 16.0 + 16.0 * A
		var al := e * k - wp * (2.0 * sqrt(k) * 0.8)
		if al.length() > 26.0: al = al.normalized() * 26.0
		_T += _B * (Vector3(0.0, I.y, I.z) * (al * _B))
	_steer = move_toward(_steer, lenk.hand * 0.55, dt * 5.0)

func _predict() -> void:
	var a := _x; var v := _v; _land_t = 9.0; _land_n = Vector3.UP
	for i in 6:
		var b := a + v * 0.17 + Vector3(0, -G * 0.5 * 0.0289, 0); v.y -= G * 0.17
		_q.from = a; _q.to = b + (b - a).normalized() * 0.6
		var r := _space.intersect_ray(_q)
		if not r.is_empty():
			if r.normal.y > 0.35: _land_n = r.normal
			_land_t = 0.17 * i + 0.17 * clampf((r.position - a).length() / maxf((b - a).length(), 0.1), 0.0, 1.0); return
		a = b

# --- Zustand nach aussen ------------------------------------------------------------------------------------------------
func _write_state(dt: float, xf: Transform3D) -> void:
	st.transform = xf; st.velocity = _v; st.angular = _w
	var fl := -_B.z; var fe := ground_n.cross(_B.x); fe = fe.normalized() if fe.length_squared() > 0.05 and (_B.y.y > 0.0 or _wh > 0) else fl      # Tempo entlang der Strasse, so wie das Hinterrad laeuft: der Tacho springt nicht, wenn die Nase hochgeht oder herunterkommt ...
	# Faellt die Nase, ist der Schwerpunkt schneller als das Hinterrad (_setzt, m/s). Der Tacho zeigt das Hinterrad. Setzt das Vorderrad nach einem Wheelie auf, geht das Mehr weich weg, sonst schenkte jeder Wheelie ein paar km/h
	if st.crashed or _air_t > 0.0: _setzt = 0.0
	elif not wf.contact and wr.contact and _kante_t > 0.4: _setzt_w = _wh > 0; _setzt = lerpf(_setzt, (_B.x * _w.dot(_B.x)).cross(_B * (com - wr.hub)).dot(fe), minf(dt * 40.0, 1.0) * smoothstep(0.0, 0.08, _front_t))
	elif _setzt != 0.0:
		var ab := _setzt * (1.0 - exp(-dt * 12.0)); _setzt = 0.0 if absf(_setzt) < 0.01 else _setzt - ab
		if _setzt_w and ab > 0.0: _v -= fe * ab
	if st.crashed: st.speed = _v.length()                                            # im Sturz zaehlt nur, wie schnell es wirklich rutscht
	elif minf(_front_t, _rear_t) < 0.15: st.speed = _v.dot(fe) - _setzt
	else: st.speed = _v.length() * signf(_v.dot(fl) + 0.01)                          # ... und zuckt nicht, wenn die Raeder beim schnellen Umlegen kurz abheben
	var lv := absf(st.speed); _zeig = lerpf(_zeig, lenk.hand * ZEIGT * smoothstep(0.8, 3.5, lv) * lerpf(1.0, 0.33, smoothstep(7.0, 24.0, lv)) if _air_t <= 0.0 and not st.crashed else 0.0, 1.0 - exp(-dt * 14.0))
	_n_lenk = clampf(_steer + _zeig, -0.78, 0.78); st.steer = _n_lenk; st.clutch = motor.clutch_pos; st.rpm = motor.rpm(); st.gear = motor.gear; st.engine_on = motor.running and not motor.aus and not motor.tot; st.limiter = motor.limiter; st.load = clampf(motor.load_f, 0.0, 1.0)
	st.susp_f = wf.s; st.susp_r = wr.s
	wf.angle = fposmod(wf.angle + wf.w * dt, TAU); wr.angle = fposmod(wr.angle + wr.w * dt, TAU); _n_wf = wf.w * dt; _n_wr = wr.w * dt; st.wheel_f = wf.angle; st.wheel_r = wr.angle
	st.spin_r = wr.slip if wr.contact else 0.0; st.slip_side = wr.vs if wr.contact else 0.0
	st.contact_f = wf.contact; st.contact_r = wr.contact; st.pos_f = wf.cp; st.pos_r = wr.cp; st.surface_f = wf.surf; st.surface_r = wr.surf
	st.airborne = _air_t > (SC_LUFT if scrape else 0.08); st.air_time = _air_t
	var on := wr.contact or _rear_t < 0.12
	# Anfang ab 0,7 m/s. Steht er danach kurz fast still (Kupplungs-Wheelie aus dem Stand), ist es immer noch derselbe Wheelie
	_wh_steht = _wh_steht + dt if _v.length() < 0.15 else 0.0
	st.wheelie = not st.crashed and on and _front_t > 0.10 and st.pitch > (0.09 if st.wheelie else 0.12) and (_v.length() > 0.7 or st.wheelie and _wh_steht < 0.4)
	if st.wheelie and _wart == "": _wart = "kupplung" if _wh_kup or motor.seit_knall < 1.3 else "gas"
	elif _front_t <= 0.0 or st.crashed: _wart = ""
	st.wheelie_art = _wart if st.wheelie else ""; st.clutch_kick = motor.knall; st.shift_hint = motor.hinweis(); st.automatik = motor.auto; st.spann = motor.spann
	st.stoppie = not st.crashed and (wf.contact or _front_t < 0.12) and _rear_t > 0.10 and st.pitch < -0.07 and _v.length() > 0.7
	st.body_x = clampf(lenk.koerper * 1.7, -1.0, 1.0); st.body_z = _lean_z

## Werte des vorigen Takts merken. Zwischen zwei Takten zeigt _process Raeder, Federn und Lenker weich dazwischen (wie Godot den Rahmen).
func _bild_vor() -> void: _p_lenk = _n_lenk; _p_sf = wf.s; _p_sr = wr.s; _p_wf = wf.angle; _p_wr = wr.angle
func _process(dt: float) -> void:
	if not _ready_ok: return
	if not heck.fertig: heck.schritt(self)
	else: heck.weiter(); heck.biegen(self, st.pitch if st.wheelie else 0.0)
	if not remote and not st.crashed:
		var f := Engine.get_physics_interpolation_fraction()
		st.steer = lerpf(_p_lenk, _n_lenk, f); st.susp_f = lerpf(_p_sf, wf.s, f); st.susp_r = lerpf(_p_sr, wr.s, f); st.wheel_f = _p_wf + _n_wf * f; st.wheel_r = _p_wr + _n_wr * f
	if remote:
		var k := 1.0 - exp(-dt * 14.0); _net_t.origin += _net_v * dt
		global_transform = global_transform.interpolate_with(_net_t, k); st.transform = global_transform
	var kr: bool = st.wheelie and st.contact_r and not st.crashed and (scrape if not remote else st.pitch > heck.th - 0.03); st.scrape = move_toward(st.scrape, 1.0 if kr else 0.0, dt * 10.0)      # Mitspieler: aus Winkel und Modell, im Paket steht nichts davon
	for n in [visual, rider, audio, fx]: if n and n.has_method("update_state"): n.update_state(st, dt)
	if not remote and _rumble > 0.01 and Input.get_connected_joypads().size() > 0:
		Input.start_joy_vibration(0, clampf(_rumble * 0.6, 0.0, 1.0), clampf(_rumble, 0.0, 1.0), 0.08)
	_rumble = move_toward(_rumble, 0.0, dt * 5.0)

func rumble(a: float) -> void: _rumble = maxf(_rumble, a)

## Netz: fremdes Moped folgt nur Daten
func set_remote(on: bool) -> void:
	if on and verschleiss: verschleiss.queue_free(); verschleiss = null
	remote = on; freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC; freeze = on; collision_layer = 8 if on else 16; collision_mask = 0 if on else MASK
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF if on else Node.PHYSICS_INTERPOLATION_MODE_INHERIT
func apply_remote(s: RefCounted) -> void:
	if not remote: set_remote(true)
	st = s; st.elektro = motor.elektro; st.stufenlos = motor.vario; _net_t = s.transform; _net_v = s.velocity
	if global_position.distance_to(_net_t.origin) > 12.0: global_transform = _net_t
