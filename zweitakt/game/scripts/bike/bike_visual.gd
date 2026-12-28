extends Node3D
## Sichtbares Moped (S51, Schwalbe): laedt res://assets/models/mopeds/<bike>.glb, zeigt je Slot genau eine Variante, faerbt und bewegt alles.
## Braucht keine Physik - Garage, Menue und Mehrspieler benutzen dasselbe Skript.
##
##   setup(bike_id, cfg)            cfg = {parts = {slot: teil_id}, colors = {lack, lack2, felge, sitz[, rahmen, motor, feder, finish]}[, design = {farbe, farbe2}]}  (Game.config()); darf beliebig oft gerufen werden
##   update_state(st, dt)           BikeState -> Lenkung, Gabel, Schwinge, Daempfer, Raeder, Tacho, Licht, Pedale, Vibration
##   marker(name) -> Node3D         ik_*, fx_exhaust, light_head, light_tail, cam_fp, speedo ... (passend zur eingebauten Variante; null = gibt es nicht)
##   zustand(alter, schmutz)        0..1 Abnutzung und Dreck (cfg.pflege = {alter, schmutz}) · putzen()
##   zeige(slot, variante)          Variante direkt einschalten (Vorschau in der Werkstatt) · farben(colors) nur umfaerben
##   fokus(slot) -> Dictionary      {pos, dist, seite} fuer die Garagenkamera (lokale Koordinaten)
##   kick()                         Kickstarter treten · parken(an) Staender
const ORT := "res://assets/models/mopeds/"
const SH := "res://shaders/moped_"
const SLOTS := ["zylinder", "kopf", "vergaser", "luftfilter", "kruemmer", "auspuff", "reifen", "felgen", "gabel", "daempfer", "bremsen", "lenker", "sitzbank", "scheinwerfer", "spiegel", "kotfluegel", "extra", "unterlicht",
	"griffe", "fussrasten", "tacho", "ruecklicht", "blinker", "gepaeck", "kennzeichen", "verkleidung", "spoiler", "buegel", "deko", "endtopf", "motor", "controller", "kuehlung", "motordeckel", "faltenbalg", "schwinge", "armaturen", "seitendeckel", "tankdeckel", "staender", "akku", "primaer", "kettenrad", "kette"]   ## fehlt ein Slot im Modell, passiert nichts
const GRUND := {extra = "ohne", unterlicht = "ohne", reifen = "strasse"}
const DIGITAL := ["eride", "beta", "ninja", "r125", "fantic", "rieju"]                                         ## Display statt Zeigertacho, keine Nadel (Shader und Werte: tacho_moped.gd)
const Tacho := preload("res://scripts/bike/tacho_moped.gd")
const Zub := preload("res://scripts/bike/bike_zubehoer.gd")                          ## Zubehoer mit eigenem Modell je Teil (assets/models/mopeds/zub, data/zubehoer_modelle.json)
## Ninja: vollverkleidet, Motor und Auspuff sitzen anders als an der Simson
const N_FOKUS := {zylinder = [Vector3(0, .45, -.05), 1.0, 1], zuendung = [Vector3(0, .45, -.05), 1.0, 1], luftfilter = [Vector3(0, .80, -.05), 1.2, 1], kruemmer = [Vector3(.03, .28, -.10), .95, 1], auspuff = [Vector3(.17, .36, .48), 1.25, 1], kupplung = [Vector3(.14, .42, .02), .7, 1], getriebe = [Vector3(-.12, .40, .02), .8, -1], ritzel = [Vector3(-.09, .40, .07), .8, -1], kette = [Vector3(-.09, .35, .40), 1.0, -1],
	reifen = [Vector3(0, .29, -.665), 1.1, 1], felgen = [Vector3(0, .29, -.665), 1.1, 1], bremsen = [Vector3(.06, .29, -.665), .75, 1], gabel = [Vector3(0, .55, -.55), 1.15, 1], daempfer = [Vector3(0, .50, .23), .9, 1], lenker = [Vector3(0, .95, -.35), 1.05, 1], griffe = [Vector3(-.26, .87, -.30), .62, -1], fussrasten = [Vector3(.18, .36, .24), .6, 1], sitzbank = [Vector3(0, .84, .45), 1.25, 1],
	tacho = [Vector3(0, .96, -.50), .55, 1], spiegel = [Vector3(.20, .98, -.62), .8, 1], scheinwerfer = [Vector3(0, .80, -.72), .95, 1], verkleidung = [Vector3(0, .70, -.35), 1.7, 1], kotfluegel = [Vector3(0, .50, -.62), 1.2, 1], ruecklicht = [Vector3(0, .92, .80), .8, 1], blinker = [Vector3(.08, .82, .69), 1.0, 1], kennzeichen = [Vector3(0, .75, .60), .9, 1], buegel = [Vector3(.20, .57, -.10), 1.0, 1], lack = [Vector3(0, .75, -.10), 1.8, 1], lack2 = [Vector3(0, .70, -.45), 1.6, 1], design = [Vector3(0, .72, -.05), 1.7, 1], gepaeck = [Vector3(0, .95, .64), 1.1, 1], deko = [Vector3(0, .95, .56), 1.6, 1]}
## R125: wie die Ninja verkleidet, Topf unter dem Motor mit dem Rohr rechts hinten
const Y_FOKUS := {zylinder = [Vector3(0, .50, -.10), 1.0, 1], zuendung = [Vector3(0, .50, -.10), 1.0, 1], luftfilter = [Vector3(0, .80, -.05), 1.2, 1], kruemmer = [Vector3(.03, .28, -.18), .95, 1], auspuff = [Vector3(.17, .38, .50), 1.25, 1], kupplung = [Vector3(.14, .39, .03), .7, 1], getriebe = [Vector3(-.12, .39, .02), .8, -1], ritzel = [Vector3(-.10, .37, .08), .8, -1], kette = [Vector3(-.10, .34, .40), 1.0, -1], kettenrad = [Vector3(-.10, .31, .66), .9, -1], schwinge = [Vector3(-.06, .34, .42), 1.1, -1],
	reifen = [Vector3(0, .295, -.662), 1.1, 1], felgen = [Vector3(0, .295, -.662), 1.1, 1], bremsen = [Vector3(-.08, .295, -.662), .75, -1], gabel = [Vector3(0, .55, -.55), 1.15, 1], faltenbalg = [Vector3(0, .50, -.58), .9, 1], daempfer = [Vector3(0, .42, .22), .9, -1], lenker = [Vector3(0, .95, -.38), 1.05, 1], griffe = [Vector3(-.28, .90, -.33), .62, -1], fussrasten = [Vector3(.18, .36, .29), .6, 1], sitzbank = [Vector3(0, .88, .50), 1.2, 1], kotfluegel = [Vector3(0, .50, -.62), 1.1, 1],
	tacho = [Vector3(0, .95, -.50), .55, 1], spiegel = [Vector3(.22, 1.05, -.62), .8, 1], scheinwerfer = [Vector3(0, .76, -.74), .95, 1], verkleidung = [Vector3(0, .70, -.35), 1.7, 1], buegel = [Vector3(.20, .50, -.05), 1.0, 1], motordeckel = [Vector3(.14, .38, .02), .75, 1], kuehlung = [Vector3(0, .56, -.36), .9, 1], vergaser = [Vector3(0, .61, .03), .8, 1], ruecklicht = [Vector3(0, .92, .88), .8, 1], blinker = [Vector3(.10, .78, .92), .9, 1], kennzeichen = [Vector3(0, .72, .96), .9, 1],
	tankdeckel = [Vector3(0, .97, -.12), .6, 1], lack = [Vector3(0, .75, -.10), 1.8, 1], lack2 = [Vector3(0, .60, -.55), 1.3, 1], design = [Vector3(0, .72, -.05), 1.7, 1], gepaeck = [Vector3(0, .97, .69), 1.1, 1], deko = [Vector3(0, .97, .60), 1.6, 1], staender = [Vector3(-.10, .16, .05), .8, -1]}
## Beta: Supermoto, alles sitzt hoeher als an der Simson
const B_FOKUS := {zylinder = [Vector3(0, 0.59, -0.12), 0.75, -1], kolben = [Vector3(0, 0.59, -0.12), 0.75, -1], kurbelwelle = [Vector3(0, 0.44, 0), 0.8, -1], membran = [Vector3(0.02, 0.6, 0.05), 0.7, -1], vergaser = [Vector3(0.02, 0.61, 0.05), 0.65, -1],
	luftfilter = [Vector3(0.05, 0.67, 0.16), 0.85, 1], kerze = [Vector3(0, 0.68, -0.14), 0.7, -1], auspuff = [Vector3(0.12, 0.58, 0.16), 1.35, 1], kruemmer = [Vector3(0.03, 0.42, -0.22), 0.8, 1], zuendung = [Vector3(-0.1, 0.44, -0.05), 0.75, -1],
	kupplung = [Vector3(0.1, 0.44, 0.03), 0.75, 1], motordeckel = [Vector3(0.1, 0.44, 0.03), 0.85, 1], getriebe = [Vector3(-0.06, 0.42, 0.06), 0.8, -1], drossel = [Vector3(0.02, 0.61, 0.05), 0.75, -1], kuehlung = [Vector3(0, 0.66, -0.24), 0.95, 1],
	ritzel = [Vector3(-0.08, 0.33, 0.55), 1.0, -1], kette = [Vector3(-0.08, 0.33, 0.45), 1.05, -1], reifen = [Vector3(0, 0.3, -0.7), 1.15, 1], felgen = [Vector3(0, 0.3, -0.7), 1.15, 1], gabel = [Vector3(0, 0.68, -0.54), 1.25, 1],
	daempfer = [Vector3(0, 0.57, 0.21), 0.8, -1], schwinge = [Vector3(0, 0.38, 0.4), 1.1, -1], bremsen = [Vector3(-0.06, 0.31, -0.67), 0.8, -1], lenker = [Vector3(0, 1.08, -0.31), 1.1, 1], griffe = [Vector3(-0.33, 1.12, -0.26), 0.62, -1],
	armaturen = [Vector3(-0.31, 1.1, -0.31), 0.62, -1], tacho = [Vector3(0.02, 1.1, -0.34), 0.55, 1], spiegel = [Vector3(-0.18, 1.06, -0.31), 0.8, -1], scheinwerfer = [Vector3(0, 1.02, -0.44), 0.9, 1], kotfluegel = [Vector3(0, 0.8, -0.58), 1.2, 1],
	sitzbank = [Vector3(0, 0.9, 0.26), 1.2, 1], sitz = [Vector3(0, 0.9, 0.26), 1.2, 1], ruecklicht = [Vector3(0, 0.94, 0.9), 0.7, 1], blinker = [Vector3(0.1, 0.96, 0.84), 0.95, 1], kennzeichen = [Vector3(-0.05, 0.72, 0.9), 1.2, -1],
	gepaeck = [Vector3(0, 0.99, 0.72), 1.15, 1], fussrasten = [Vector3(0.14, 0.36, 0.14), 0.65, 1], buegel = [Vector3(0, 0.36, -0.05), 1.1, 1], verkleidung = [Vector3(0, 0.82, -0.05), 1.7, 1], deko = [Vector3(0, 1.0, 0.2), 2.2, 1],
	design = [Vector3(0, 0.78, 0.02), 1.6, 1], lack = [Vector3(0, 0.78, 0.02), 1.6, 1], lack2 = [Vector3(0, 0.8, -0.58), 1.3, 1]}
## E Ride: Raeder, Bank und Lenker sitzen hoeher als an der Simson, dazu Akku, Controller und Motor
const J_FOKUS := {zylinder = [Vector3(-.02, .28, .20), .80, -1], kolben = [Vector3(-.02, .28, .20), .80, -1], kurbelwelle = [Vector3(-.10, .28, .36), .80, -1], vergaser = [Vector3(-.05, .43, .37), .60, -1], luftfilter = [Vector3(-.11, .44, .47), .75, -1], membran = [Vector3(-.03, .39, .35), .60, -1], zuendung = [Vector3(.10, .29, .34), .70, 1],
	motordeckel = [Vector3(-.13, .27, .48), .95, -1], variomatik = [Vector3(-.13, .28, .40), .80, -1], gewichte = [Vector3(-.13, .28, .36), .70, -1], riemen = [Vector3(-.13, .27, .48), .85, -1], gegenfeder = [Vector3(-.13, .26, .60), .70, -1], kupplung = [Vector3(-.13, .26, .60), .70, -1], primaer = [Vector3(-.12, .26, .62), .80, -1],
	auspuff = [Vector3(.15, .28, .55), 1.25, 1], kruemmer = [Vector3(.11, .22, .20), .80, 1], kuehlung = [Vector3(0, .42, -.40), .95, 1], reifen = [Vector3(0, .25, -.657), 1.05, 1], felgen = [Vector3(0, .25, -.657), 1.05, 1], bremsen = [Vector3(-.06, .25, -.62), .75, -1], gabel = [Vector3(0, .42, -.56), 1.10, 1], daempfer = [Vector3(0, .48, .01), .60, -1],
	lenker = [Vector3(0, 1.06, -.20), 1.0, 1], griffe = [Vector3(-.29, 1.05, -.18), .60, -1], armaturen = [Vector3(-.26, 1.05, -.21), .60, -1], tacho = [Vector3(0, 1.10, -.20), .55, 1], spiegel = [Vector3(.20, 1.17, -.22), .80, 1], scheinwerfer = [Vector3(0, .76, -.56), .95, 1], verkleidung = [Vector3(0, .80, -.40), 1.5, 1], kotfluegel = [Vector3(0, .42, -.62), 1.2, 1],
	sitzbank = [Vector3(0, .80, .24), 1.2, 1], fussrasten = [Vector3(.15, .34, .0), .85, 1], staender = [Vector3(-.05, .18, .28), .90, -1], buegel = [Vector3(.18, .26, -.05), 1.1, 1], ruecklicht = [Vector3(0, .84, .84), .75, 1], blinker = [Vector3(.10, .82, .82), .95, 1], kennzeichen = [Vector3(0, .69, .79), .80, 1], gepaeck = [Vector3(0, 1.05, .80), 1.35, 1], spoiler = [Vector3(0, .93, .74), 1.2, 1]}   ## Jetforce: liegender Motor unter dem Trittbrett, Antrieb links
const E_FOKUS := {akku = [Vector3(0, .62, .0), 1.15, 1], drossel = [Vector3(0, .42, .02), 1.0, 1], controller = [Vector3(0, .56, -.20), .85, 1], motor = [Vector3(.05, .38, .02), .75, 1], kuehlung = [Vector3(0, .50, -.10), .95, 1], primaer = [Vector3(-.06, .40, .09), .75, -1],
	kettenrad = [Vector3(.06, .33, .60), .8, 1], kette = [Vector3(.06, .37, .38), .95, 1], schwinge = [Vector3(.05, .38, .38), 1.1, 1], daempfer = [Vector3(.04, .60, .16), .75, 1], felgen = [Vector3(0, .33, -.63), 1.15, 1], reifen = [Vector3(0, .33, -.63), 1.15, 1], bremsen = [Vector3(-.05, .33, -.62), .72, -1], gabel = [Vector3(0, .66, -.50), 1.2, 1],
	lenker = [Vector3(0, 1.02, -.28), 1.0, 1], griffe = [Vector3(-.33, 1.04, -.23), .6, -1], armaturen = [Vector3(-.28, 1.05, -.25), .6, -1], tacho = [Vector3(0, 1.06, -.26), .55, 1], scheinwerfer = [Vector3(0, .97, -.38), .8, 1], verkleidung = [Vector3(0, .88, -.42), 1.2, 1], sitzbank = [Vector3(0, .86, .28), 1.2, 1],
	kennzeichen = [Vector3(0, .78, .88), .85, 1], ruecklicht = [Vector3(0, .88, .84), .75, 1], blinker = [Vector3(.05, .88, .78), .95, 1], gepaeck = [Vector3(0, .95, .58), 1.1, 1], fussrasten = [Vector3(.17, .32, .17), .6, 1], buegel = [Vector3(.08, .34, -.08), .95, 1], kotfluegel = [Vector3(0, .74, -.56), 1.25, 1]}
## Reihenfolge wie PAL in blender/moped_kit.py: Farbe (sRGB), Metall | Rauheit, Lage (0 Guss 1 Leder 2 Gummi 3 Kratzer 4 Riefen entlang U), Staerke, Massstab | Streuung, Kratzer, Schmutz, Glanz | Rostneigung, blanke Kanten, truebe Flecken, Korn (mm)
const PALETTE := [
	[Color(.90, .90, .915), 1.0, .045, 3, .07, 1.0, .02, .30, .60, .5, .45, .0, .13, .4],      # chrom
	[Color(.725, .745, .765), .88, .41, 0, .62, 1.5, .26, .12, 1.0, .5, .0, .8, .0, .4],         # motor (Guss, hell und kuehl)
	[Color(.80, .81, .82), 1.0, .30, 4, .16, 1.0, .10, .25, .85, .5, .0, .5, .10, .2],            # alu
	[Color(.70, .70, .69), 1.0, .36, 3, .25, 1.0, .12, .30, .95, .5, .65, .4, .14, .4],           # stahl (verzinkt)
	[Color(.063, .067, .073), .0, .19, 2, .05, 1.0, .05, .22, .85, .55, .32, .8, .0, .5],         # schwarz (Rahmenlack)
	[Color(.169, .173, .180), .0, .46, 2, .55, 1.0, .14, .14, .8, .45, .0, .35, .0, .5],          # plastik
	[Color(.150, .150, .150), .0, .78, 2, .9, 1.0, .20, .06, .95, .40, .0, .3, .0, .5],           # gummi
	[Color(.178, .183, .192), .0, .80, 2, 1.1, 1.0, .16, .06, .85, .40, .0, .2, .0, .5],          # reifen
	[Color(.105, .108, .114), .0, .31, 1, .30, 1.0, .14, .06, .60, .64, .0, .2, .0, .9],          # sitz
	[Color(.82, .825, .835), 1.0, .20, 4, .10, 1.0, .08, .18, .75, .5, .15, .3, .12, .2],         # felge
	[Color(.075, .076, .08), .0, .24, 2, .06, 1.0, .06, .14, .8, .55, .45, .6, .0, .5],           # feder
	[Color(.62, .035, .03), .75, .27, 3, .15, 1.0, .06, .16, .6, .5, .0, .5, .0, .4],            # rot (eloxiert)
	[Color(.90, .895, .87), .0, .20, 2, .0, 1.0, .05, .05, .8, .55, .0, .0, .0, .5],              # keramik
	[Color(.74, .60, .38), 1.0, .36, 3, .2, 1.0, .14, .20, .85, .5, .0, .5, .20, .4],             # messing
	[Color(.72, .70, .67), 1.0, .33, 3, .30, 1.0, .18, .30, .65, .5, .55, .4, .10, .4],           # heiss (Stahlblech roh)
	[Color(.50, .30, .10), .0, .16, 2, .0, 1.0, .05, .05, .3, .60, .0, .0, .0, .5],               # schlauch
	[Color(.96, .97, .98), 1.0, .02, 3, .0, 1.0, .0, .02, .12, .5, .0, .0, .0, .4],               # spiegel
	[Color(.90, .90, .885), .0, .42, 2, .0, 1.0, .05, .05, .4, .45, .0, .0, .0, .5],              # dekorw
	[Color(.03, .16, .56), .65, .22, 3, .0, 1.0, .05, .12, .4, .55, .0, .4, .0, .4],              # nitro
	[Color(.93, .93, .93), .0, .35, 2, .0, 1.0, .05, .05, .3, .5, .0, .0, .0, .5],                # dekor
	[Color(.88, .88, .87), .0, .22, 2, .0, 1.0, .05, .08, .5, .55, .0, .0, .0, .5],               # dekor2
	[Color(.95, .28, .06), .0, .40, 2, .0, 1.0, .0, .0, .0, .4, .0, .0, .0, .5],                  # zeiger
	[Color(.22, .45, .60), .0, .06, 2, .0, 1.0, .0, .0, .2, .7, .0, .0, .0, .5],                  # glas2
	[Color(.150, .150, .150), .0, .72, 2, .7, 1.0, .18, .05, .9, .40, .0, .2, .0, .5],            # gummi_flex
	[Color(.84, .83, .81), 1.0, .15, 4, .08, 1.0, .06, .20, .5, .5, .0, .3, .08, .2],             # edelstahl (poliert)
	[Color(.73, .69, .64), 1.0, .22, 4, .12, 1.0, .08, .14, .4, .5, .0, .3, .06, .2],             # titan
	[Color(.33, .27, .20), .0, .90, 2, .5, 1.0, .10, .0, .9, .35, .0, .0, .0, .5],                # hitzeband
	[Color(.72, .72, .715), 1.0, .32, 3, .25, 1.0, .10, .25, .9, .5, .5, .5, .14, .4],            # schraube (B = Zustand)
	[Color(.74, .63, .37), 1.0, .36, 3, .20, 1.0, .12, .20, .9, .5, .5, .5, .10, .4],             # gelbzink
	[Color(.52, .535, .545), .74, .52, 0, .55, 1.5, .22, .10, .95, .5, .0, .6, .0, .4],           # zinkguss (Vergaser)
	[Color(.647, .659, .667), .85, .42, 4, .42, 1.0, .10, .18, .85, .5, .0, .5, .0, .2],          # gabelalu
	[Color(.78, .79, .80), 1.0, .25, 4, .42, 1.0, .10, .15, .8, .5, .0, .5, .0, .2],              # gefraest
	[Color(.66, .67, .68), .74, .56, 0, .80, 1.4, .20, .04, 1.0, .5, .0, .8, .0, .45],           # rippen
	[Color(.50, .50, .50), .66, .54, 0, 1.0, 1.2, .20, .06, 1.0, .5, .35, .7, .0, .6],          # grauguss
	[Color(.14, .14, .145), .55, .42, 3, .25, 1.0, .12, .15, .9, .5, .5, .6, .0, .4],             # bruenier
	[Color(.36, .35, .34), .90, .36, 3, .25, 1.0, .12, .15, .95, .5, .7, .6, .0, .4],             # kette
	[Color(.120, .120, .124), .0, .52, 2, .8, 1.0, .16, .10, .65, .45, .0, .3, .0, .5],           # kasten
	[Color(.105, .105, .108), .0, .40, 2, .12, 1.0, .10, .08, .85, .48, .0, .0, .0, .5],          # kabel
	[Color(.070, .072, .076), .0, .34, 0, .55, 1.0, .12, .05, .95, .50, .9, .6, .0, .6]]          # naht (Schweissnaht unter Rahmenlack)
const ANBAU := ["griffe", "fussrasten", "tacho", "ruecklicht", "blinker", "gepaeck", "kennzeichen", "verkleidung", "spoiler", "buegel", "deko", "extra"]
const LEUCHT := {blau = Color(.10, .35, 1.0), rot = Color(1.0, .05, .04), gruen = Color(.10, 1.0, .25), lila = Color(.62, .12, 1.0)}
const FOKUS := {                                                          ## lokale Blickpunkte: Ort, Abstand, Seite (+1 rechts)
	zylinder = [Vector3(0, .43, -.10), .75, 1], kolben = [Vector3(0, .43, -.10), .75, 1], kurbelwelle = [Vector3(0, .30, -.05), .8, 1], vergaser = [Vector3(0, .44, .02), .6, -1], luftfilter = [Vector3(0, .45, .08), .7, -1],
	auspuff = [Vector3(.12, .22, .30), 1.25, 1], zuendung = [Vector3(0, .30, -.05), .7, 1], kupplung = [Vector3(0, .30, -.05), .7, -1], getriebe = [Vector3(0, .27, .06), .8, -1], ritzel = [Vector3(.05, .27, .15), .8, 1], kette = [Vector3(.05, .27, .45), .9, 1],
	reifen = [Vector3(0, .27, -.605), 1.05, 1], felgen = [Vector3(0, .27, -.605), 1.05, 1], gabel = [Vector3(0, .55, -.50), 1.15, 1], daempfer = [Vector3(.10, .45, .51), .8, 1], bremsen = [Vector3(0, .27, -.605), .75, 1],
	lenker = [Vector3(0, .98, -.22), 1.05, 1], sitzbank = [Vector3(0, .72, .50), 1.2, 1], scheinwerfer = [Vector3(0, .84, -.45), .85, 1], spiegel = [Vector3(-.28, 1.12, -.22), .8, -1], kotfluegel = [Vector3(0, .45, -.60), 1.3, 1], extra = [Vector3(0, .74, .86), 1.1, 1], unterlicht = [Vector3(0, .22, .0), 1.7, 1], lack = [Vector3(0, .72, -.04), 1.35, 1], lack2 = [Vector3(0, .45, -.60), 1.3, 1], sitz = [Vector3(0, .72, .50), 1.2, 1],
	kruemmer = [Vector3(.06, .27, -.10), .62, 1], griffe = [Vector3(-.30, 1.02, -.20), .62, -1], fussrasten = [Vector3(.13, .25, .13), .6, 1], tacho = [Vector3(.05, .98, -.33), .55, 1], ruecklicht = [Vector3(0, .56, .96), .75, 1], blinker = [Vector3(.10, .58, .92), .95, 1],
	gepaeck = [Vector3(0, .72, .90), 1.1, 1], kennzeichen = [Vector3(0, .42, .97), .8, 1], verkleidung = [Vector3(0, .80, -.40), 1.4, 1], spoiler = [Vector3(0, .85, .95), 1.4, 1], buegel = [Vector3(.10, .35, -.10), 1.1, 1], deko = [Vector3(0, .95, .95), 1.7, 1], design = [Vector3(0, .62, .05), 1.6, 1]}
static var _teile := {}                                                    ## gemeinsam genutzte Texturen/Shader/PackedScenes

var bike := ""
var varianten := {}                                                        ## slot -> sichtbare Variante
var model: Node3D
var kn := {}                                                               ## Knotenname -> Node3D
var mats := {}                                                             ## Materialname -> Material (nur dieses Moped)
var lampe: SpotLight3D
var ruecklicht: OmniLight3D
var unterboden: SpotLight3D
var schatten_scheinwerfer := false                                         ## teuer; Einstellungen "ultra" darf es einschalten
var _ruhe := {}
var _d := {}                                                               ## Daempfer-Masse je Variante
var _t := 0.0
var _phase := 0.0
var tacho := Tacho.new()                                                   ## Zeiger und Display. tacho.zahl = Tempo, wie es auch im Bild steht
var _staender := 1.0
var _staender_ziel := 1.0
var _kick := 0.0
var _gang := 0
var _schalt := 0.0
var _lief := true
var _licht := 0.0
var _brems := 0.0
var _r_schwinge := Vector3(0, -.02, .39)
var _r_vorn := Vector3.ZERO                                                ## Langschwinge vorn (Schwalbe, Star, Habicht): Lager -> Achse
var _dv := {}
var _bau := {}                                                            ## Zubehoer am Lenker: Lage am Serienlenker, so wie es gebaut wurde
var _glut := 0.0                                                          ## Kruemmer: 0 kalt .. 1 glueht
var _glut_mat: ShaderMaterial
var anbau: Node                                                            ## bike_anbau.gd (Teile-Bausatz), falls vorhanden

# ---------------------------------------------------------------- Aufbau
var _satzweise := false; var _reihe := {}; var _reihe_n := -1
## Namen der Knoten eines Platzes (alles vor dem ersten "__"). Ein Moped hat ueber 600 Knoten, darum nicht fuer jeden Platz alle durchgehen
func knoten(slot: String) -> Array:
	if _reihe_n != kn.size():
		_reihe.clear(); _reihe_n = kn.size()
		for k: String in kn: _reihe.get_or_add(k.get_slice("__", 0), []).append(k)
	return _reihe.get(slot, [])
func setup(bike_id: String, cfg: Dictionary) -> void:
	if bike_id != bike or model == null: _laden(bike_id)
	var teile: Dictionary = cfg.get("parts", {})
	Zub.aufdecken(self); _satzweise = true                                    # verdecken() geht ueber alle Plaetze: einmal am Ende statt nach jedem der 60 Plaetze (32 -> 3 ms)
	for s in SLOTS: zeige(s, _variante(s, teile.get(s, "")))
	_satzweise = false; Zub.verdecken(self); _farben = cfg.get("colors", {}); _design(_variante("design", teile.get("design", "")), cfg.get("design", {}))
	if anbau == null and ResourceLoader.exists("res://scripts/bike/bike_anbau.gd"):
		var s: GDScript = load("res://scripts/bike/bike_anbau.gd"); if s and s.can_instantiate(): anbau = s.new() as Node; if anbau: add_child(anbau)
	if anbau and anbau.has_method("setup"): anbau.setup(self, cfg)
	_traeger(); _lagen(); _pflege_lesen(cfg); tacho.neu(self, cfg); grafik()

## Nur auf "niedrig" (0.2.4.1): Ein Moped hat 50 bis 90 Netze. Dort werfen nur Teile ab 45 cm einen Schatten (den Rest sieht im Schatten keiner), und die Fernstufen greifen etwas frueher.
## Auf den anderen Stufen bleibt alles, wie es gebaut ist. Ruft setup(), zeige(), der Stufenwechsel und jeder Sparschritt (world/sky.gd)
var _sparsam := false
func grafik(p := "") -> void:
	var w: Node = (Engine.get_main_loop() as SceneTree).root
	if not is_in_group("spart"): add_to_group("spart"); var e := w.get_node_or_null("Events"); if e and e.has_signal("graphics_changed"): e.graphics_changed.connect(grafik)
	if p == "": var g := w.get_node_or_null("Game"); p = str(g.settings.get("preset", "hoch")) if g and g.settings is Dictionary else "hoch"
	var tief := p == "niedrig"; if model == null or not tief and not _sparsam: return
	_sparsam = tief; var fein: float = [1.5, 1.7, 2.0, 2.4][clampi(int(load("res://scripts/world/sky.gd").karg()) if tief else 0, 0, 3)]          # erst hier laden: sky.gd braucht Game, das es in kleinen Pruefungen nicht gibt
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if tief:
			if not mi.has_meta("fein"): mi.set_meta("fein", mi.lod_bias)
			mi.lod_bias = minf(fein, float(mi.get_meta("fein")))
			if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and mi.mesh and mi.mesh.get_aabb().size.length() < .45: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.set_meta("stumm", true)
		else:
			if mi.has_meta("fein"): mi.lod_bias = mi.get_meta("fein"); mi.remove_meta("fein")
			if mi.has_meta("stumm"): mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON; mi.remove_meta("stumm")
func sparen() -> void: grafik()

## Lachgas und Rakete stehen auf dem Serientraeger: ohne ihn bleibt er stehen, auf Koffer oder Box wandern sie nach oben
func _traeger() -> void:
	var e := str(varianten.get("extra", "ohne")); var k: Node3D = kn.get("extra__" + e); if k == null or e == "ohne": return   # extra__ohne = Gummigurt am Traeger
	k.position = (_ruhe["extra__" + e] as Transform3D).origin; var g := str(varianten.get("gepaeck", "stock")); if g == "stock": return
	if anbau and anbau.has_method("teile"):
		for t: Node3D in anbau.teile("gepaeck"):
			var o := t.get_node_or_null(NodePath(String(t.name) + "__oben")) as Node3D; if o: k.position += Vector3(0, t.position.y + o.position.y - .672, t.position.z + o.position.z - .926); return
	if kn.has("gepaeck__stock"): (kn.gepaeck__stock as Node3D).visible = true

func _laden(id: String) -> void:
	if model: model.queue_free(); model = null
	bike = id; kn.clear(); _reihe_n = -1; mats.clear(); _ruhe.clear(); _d.clear(); _dv.clear(); _bau.clear(); varianten.clear(); _tief = 0.0; _r_vorn = Vector3.ZERO
	var p := ORT + id + ".glb"
	if not ResourceLoader.exists(p): p = ORT + "s51.glb"
	model = (load(p) as PackedScene).instantiate() if ResourceLoader.exists(p) else Node3D.new()
	if id == "jet": _spiegel_bauen()
	model.name = "Modell"; add_child(model); _material_bauen()
	for n: Node in model.find_children("*", "Node3D", true, false): kn[String(n.name)] = n; _ruhe[String(n.name)] = (n as Node3D).transform
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D; mi.lod_bias = 2.4                      # Heldenobjekt: feinere Stufen laenger halten
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i); var mn := String(m.resource_name) if m else "teil"
			if mats.has(mn): mi.set_surface_override_material(i, mats[mn])
	if bike in ["fantic", "rieju"] and kn.has("sitzbank__stock__oben"):          # Bankbezug aus dem Dekorbogen: seidenmatt statt Klarlack
		var sm := (mats.lack as ShaderMaterial).duplicate() as ShaderMaterial; sm.set_shader_parameter("matt", 1.0); (kn["sitzbank__stock__oben"] as MeshInstance3D).set_surface_override_material(0, sm)
	for v: String in ["stock", "sport", "offroad"]: _daempfer_messen(v)
	if kn.has("swing_f") and kn.has("wheel_f"):
		var sw := kn.swing_f as Node3D; _r_vorn = (kn.wheel_f as Node3D).position
		for q: String in ["l", "r"]:
			var o: Node3D = kn.get("daempfer_f__" + q); var u: Node3D = kn.get("daempfer_f__%s__u" % q); var f := kn.get("daempfer_f__%s__f" % q) as MeshInstance3D
			if o and u and f: _dv[q] = {L = u.position.length(), f = f.get_aabb().size.y, unten = sw.transform.affine_inverse() * (o.transform * u.position)}
	if kn.has("wheel_r"): _r_schwinge = (kn.wheel_r as Node3D).position
	_lichter()

## Laenge und Befestigung eines Federbeins (in Ruhelage), damit es beim Einfedern mitgeht
func _daempfer_messen(v: String) -> void:
	if v == "" or _d.has(v) or not kn.has("daempfer__" + v) or not kn.has("swingarm"): return
	var u: Node3D = kn.get("daempfer__%s__u" % v); var f := kn.get("daempfer__%s__f" % v) as MeshInstance3D; var o: Node3D = kn["daempfer__" + v]
	if u == null or f == null: return
	_d[v] = {L = u.position.length(), f = f.get_aabb().size.y, unten = (_ruhe.swingarm as Transform3D).affine_inverse() * (_ruhe_im_modell(o) * u.position), winkel = _ruhe_im_modell(o).basis}

## Jetforce: Das Modell ist wie sein Vorbild ohne Spiegel gebaut. Ab Werk gehoeren zwei dran, die entstehen hier an den Haltepunkten der Lenkerhaube
func _spiegel_bauen() -> void:
	var st := model.find_child("steer", true, false) as Node3D; if st == null: return
	var schwarz := StandardMaterial3D.new(); schwarz.albedo_color = Color(.022, .023, .026); schwarz.roughness = .40
	var glas := StandardMaterial3D.new(); glas.albedo_color = Color(.86, .89, .92); glas.metallic = 1.0; glas.roughness = .04
	var arm := CylinderMesh.new(); arm.top_radius = .0065; arm.bottom_radius = .0095; arm.height = 1.0; arm.radial_segments = 12; arm.rings = 1
	var kopf := SphereMesh.new(); kopf.is_hemisphere = true; kopf.radius = .5; kopf.height = .5; kopf.radial_segments = 28; kopf.rings = 10
	var platte := CylinderMesh.new(); platte.top_radius = .5; platte.bottom_radius = .5; platte.height = 1.0; platte.radial_segments = 28; platte.rings = 1
	for q: String in ["l", "r"]:
		var m := model.find_child("anb_spiegel_" + q, true, false) as Node3D; if m == null: continue
		var sg := -1.0 if q == "l" else 1.0; var u := Vector3(0, -.012, 0); var o := Vector3(sg * .088, .112, -.022); var c := Vector3(sg * .128, .138, -.004)
		var hin := (o - u).normalized(); var quer := hin.cross(Vector3.BACK).normalized(); var dreh := Basis(Vector3.UP, -sg * .16) * Basis(Vector3.RIGHT, .10)      # leicht zum Fahrer
		var t := SurfaceTool.new(); t.begin(Mesh.PRIMITIVE_TRIANGLES); t.append_from(arm, 0, Transform3D(Basis(quer, hin * (o - u).length(), quer.cross(hin)), (u + o) * .5))
		var vor := dreh * Basis(Vector3.RIGHT, -PI / 2.0)                                                    # y des Koerpers zeigt nach vorn
		t.append_from(kopf, 0, Transform3D(vor * Basis.from_scale(Vector3(.152, .070, .094)), c)); t.append_from(platte, 0, Transform3D(vor * Basis.from_scale(Vector3(.152, .004, .094)), c)); var netz := t.commit()
		t = SurfaceTool.new(); t.begin(Mesh.PRIMITIVE_TRIANGLES); t.append_from(platte, 0, Transform3D(vor * Basis.from_scale(Vector3(.140, .002, .082)), c + dreh * Vector3(0, 0, .0022))); t.commit(netz)
		netz.surface_set_material(0, schwarz); netz.surface_set_material(1, glas)
		var mi := MeshInstance3D.new(); mi.name = "spiegel__stock" + ("" if q == "l" else "__r"); mi.mesh = netz; mi.position = m.position; mi.visible = false; st.add_child(mi)

## Ruhelage jedes Netzes an die Shader geben (Staub, Orangenhaut, Lackdesign rechnen in Moped-Koordinaten); Raeder: cos = sin = 0
func _lagen() -> void:
	var a := Vector4(605, 285, -605, 285)
	for q: Array in [["wheel_f", 0], ["wheel_r", 2]]:
		if kn.has(q[0]): var o := _ruhe_im_modell(kn[q[0]] as Node3D).origin * 1000.0; a[q[1]] = -o.z; a[int(q[1]) + 1] = o.y
	for m: Material in mats.values(): if m is ShaderMaterial: (m as ShaderMaterial).set_shader_parameter("achsen", a)
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		var e := n; var im_rad := false
		while e != model and e != null: im_rad = im_rad or String(e.name).begins_with("wheel_"); e = e.get_parent()
		var t := _ruhe_im_modell(n as Node3D); (n as MeshInstance3D).set_instance_shader_parameter("lage", Vector4() if im_rad else Vector4(t.origin.y, t.origin.z, t.basis.y.normalized().y, t.basis.y.normalized().z))

func _ruhe_im_modell(n: Node3D) -> Transform3D:
	var t: Transform3D = _ruhe.get(String(n.name), n.transform); var p := n.get_parent()
	while p != null and p != model: t = (_ruhe.get(String(p.name), (p as Node3D).transform) as Transform3D) * t; p = p.get_parent()
	return t

func _im_modell(n: Node3D) -> Transform3D:
	var t := n.transform; var p := n.get_parent()
	while p != null and p != model: t = (p as Node3D).transform * t; p = p.get_parent()
	return t

func _variante(slot: String, teil: Variant) -> String:
	var v := ""; var id := str(teil); var g := get_node_or_null("/root/Game") if is_inside_tree() else (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
	if g and id != "": id = str(g.part(id).get("groesse_von", id))           # Teil in fremder Groesse (Kopf fuer den 60er): sieht aus wie das Grundteil
	if not Zub.eintrag(bike, slot, id).is_empty(): return id
	if g and id != "":
		v = str(g.part(id).get("visual", "")); var wie := str(g.part(id).get("wie", ""))
		if wie != "" and not _gibt(slot, v): v = wie                          # Teil ohne eigenes Modell: sieht aus wie das ähnlichste vorhandene
	if v == "" and id != "" and _gibt(slot, id): v = id                     # Vorschau: direkt der Variantenname
	return v if v != "" else _grund(slot)

## Serienteil am Modell (die E Ride steht ab Werk auf Gelaendereifen)
func _grund(slot: String) -> String: return "gelaende" if slot == "reifen" and bike == "eride" else "jt_ken_stock" if slot == "kennzeichen" and bike == "jet" else "ken_stock" if slot == "kennzeichen" and not Zub.eintrag(bike, slot, "ken_stock").is_empty() else str(GRUND.get(slot, "stock"))

func _gibt(slot: String, v: String) -> bool:
	if slot == "felgen" and v in ["schwarz", "gold"] or slot == "unterlicht" and LEUCHT.has(v) or v == "ohne" or not Zub.eintrag(bike, slot, v).is_empty(): return true
	for k: String in knoten(slot): if k == slot + "__" + v or k.begins_with(slot + "__" + v + "__"): return true
	return slot in ANBAU and _im_satz(slot + "__" + v)

## Steht das Bauteil im Bausatz teile.glb? (Die Namen werden einmal gelesen)
static func _im_satz(n: String) -> bool:
	if not _teile.has("satz"):
		var l := {}; var ps := _res(ORT + "teile.glb") as PackedScene
		if ps:
			var s := ps.get_state()
			for i in s.get_node_count(): var q := String(s.get_node_name(i)).split("__"); if q.size() > 1: l[q[0] + "__" + q[1]] = true
		_teile.satz = l
	return (_teile.satz as Dictionary).has(n)

func zeige(slot: String, v: String) -> void:
	if not _gibt(slot, v): v = _grund(slot)                                  # Bausatz-Teile (teile.glb) zeigt bike_anbau.gd
	var zub := Zub.eintrag(bike, slot, v)
	if not zub.is_empty():
		if not Zub.einbauen(self, slot, v, zub): v = _grund(slot)
		elif slot == "daempfer": _daempfer_messen(v)
	varianten[slot] = v; var netz := str(zub.get("wie", v))
	if slot == "felgen" and v in ["schwarz", "gold"]: netz = "stock"
	if slot == "unterlicht" and not zub.has("netz"): netz = "ohne" if v == "ohne" else "led"
	for k: String in knoten(slot):
		if not k.begins_with(slot + "__"): continue
		var q := k.split("__"); if q.size() == 3 and slot == "daempfer" and q[2] != "arm": continue   # Feder und Rohr haengen am Oberteil; "arm" = Lasche an der Schwinge
		(kn[k] as Node3D).visible = q[1] == netz or zub.has("mit") and k in zub.mit
	if slot in ["kennzeichen", "kotfluegel"] and kn.has("kennzeichen__stock__platte"): (kn["kennzeichen__stock__platte"] as Node3D).visible = varianten.get("kennzeichen", "stock") == "stock" and varianten.get("kotfluegel", "stock") == "stock"   # SR50: Traeger am Kotfluegel, faellt mit jedem anderen Halter weg
	if slot in ["kennzeichen", "kotfluegel"] and kn.has("kennzeichen__stock__arm"): (kn["kennzeichen__stock__arm"] as Node3D).visible = "kennzeichen__stock__arm" in Zub.eintrag(bike, "kennzeichen", str(varianten.get("kennzeichen", "stock"))).get("mit", []) or varianten.get("kennzeichen", "stock") == "stock" and (kn.has("anb_kennzeichen__" + str(varianten.get("kotfluegel", "")).trim_prefix("kot_")) or bike in DIGITAL)   # nur am hinten gekuerzten Blech braucht der Halter einen Ausleger (nicht am lackierten)
	if slot in ["ruecklicht", "blinker"] and kn.has("heckbock"): (kn["heckbock"] as Node3D).visible = varianten.get("ruecklicht", "stock") != "ohne" or varianten.get("blinker", "stock") != "ohne"   # Haltearme unter der Bank: ohne Ruecklicht und Blinker ist das Heck ganz frei
	match slot:
		"felgen": _felge_faerben()
		"lenker", "spiegel", "griffe", "armaturen", "blinker", "verkleidung", "bremsen", "kennzeichen":
			_lenker_setzen(); if slot == "verkleidung" and not _satzweise and bike == "beta": farben(_farben)
		"kruemmer": _glut_zeigen()
		"unterlicht":
			var an := v != "ohne"; if unterboden: unterboden.visible = an
			if an:
				var c: Color = LEUCHT.get(v, Color.from_string(str(zub.get("farbe", "")), Color(.2, .4, 1))); if unterboden: unterboden.light_color = c
				(mats.unterlicht as StandardMaterial3D).emission = c; (mats.unterlicht as StandardMaterial3D).albedo_color = c * .4
	if not _satzweise: Zub.verdecken(self); if _sparsam: grafik()

## Spiegel, Seriengriffe und Lenkerendenblinker wandern mit dem Lenker
func _lenker_setzen() -> void:
	var sf := "" if varianten.get("lenker", "stock") == "stock" else "__" + str(varianten.lenker); _anschlag = float(ANSCHLAG.get(bike + "/" + str(varianten.get("lenker", "stock")), ANSCHLAG.get(bike, .62)))
	for a: Array in [["spiegel__stock", "l"], ["spiegel__sport", "l"], ["spiegel__sport__r", "r"]]:
		var m: Node3D = kn.get("anb_spiegel_%s%s" % [a[1], sf]); if m and kn.has(a[0]): (kn[a[0]] as Node3D).position = m.position
	for q: String in ["l", "r"]:
		var h: Node3D = kn.get("ik_hand_%s%s" % [q, sf]); var g: Node3D = kn.get("griffe__stock__" + q); if h and g: g.transform = h.transform
		var e: Node3D = kn.get("anb_blinker_v%s%s" % [q, sf]); var b: Node3D = kn.get("blinker__stock__v" + q); if e and b and kn.has("anb_blinker_v%s__stummel" % q): b.transform = e.transform   # Lenkerendenblinker (Schwalbe, Star, Habicht)
	# Zubehoer am Lenker (Griffe, Hebel, Spiegel, Lenkerendenblinker) ist am Serienlenker gebaut und wandert mit dem Griff oder dem Spiegelfuss mit
	for s: String in ["griffe", "armaturen", "spiegel", "blinker", "bremsen"]:
		var w := str(varianten.get(s, "stock")); var folgt := str(Zub.eintrag(bike, s, w).get("folgt", "griff" if s in ["griffe", "armaturen"] else ("spiegel" if s == "spiegel" else "")))
		if folgt == "" or s != "armaturen" and w == "stock": continue
		for k: String in knoten(s):
			if not k.begins_with(s + "__" + w + "__"): continue
			var q := k.right(1); var x := kn[k] as MeshInstance3D; if x == null or not q in ["l", "r"]: continue
			if not _mit_marke(k, ("ik_hand_" if folgt == "griff" else "anb_spiegel_") + q, sf, folgt == "griff"): continue
			if s == "armaturen" and w == "stock" and sf in ["__enduro", "__stummel"]: x.visible = false      # diese beiden Umbaulenker im Moped tragen ihre Hebel selbst
	_mit_marke("bremspumpe_serie", "ik_hand_r", sf, true)                          # R125: die Pumpe klemmt neben dem Griff
	_heckblinker_setzen(); _scheibe_setzen(sf); _display_setzen(sf)

## stellt den Knoten k dorthin, wo die Marke am neuen Lenker sitzt (gebaut ist er am Serienlenker); dreh = auch die Drehung des Griffs mitnehmen
func _mit_marke(k: String, marke: String, sf: String, dreh: bool) -> bool:
	var x := kn.get(k) as Node3D; var neu: Node3D = kn.get(marke + sf); var alt: Node3D = kn.get(marke); if x == null or neu == null or alt == null: return false
	if not _bau.has(k): _bau[k] = _ruhe.get(k, x.transform)
	var t: Transform3D = _bau[k]; if dreh: t = neu.transform * alt.transform.affine_inverse() * t
	else: t.origin += neu.position - alt.position
	x.transform = t; _ruhe[k] = t; if has_meta("krumm"): (get_meta("krumm").ruhe as Dictionary).erase(k)
	return true

## R125: die hinteren Blinker sitzen am Kennzeichenhalter. Jeder Halter bringt die Marken anb_blinker_hl/hr__<id> mit, ohne Halter kommen sie direkt ans Heck
const HECKBLINKER := {"r125": Vector3(.084, .868, .800)}
func _heckblinker_setzen() -> void:
	if not HECKBLINKER.has(bike): return
	var w := str(varianten.get("kennzeichen", "stock"))
	for k: String in knoten("blinker"):
		if not k.ends_with("__hl") and not k.ends_with("__hr"): continue
		var x := kn[k] as Node3D; var alt: Node3D = kn.get("anb_blinker_" + k.right(2)); if x == null or alt == null: continue
		if not _bau.has(k): _bau[k] = _ruhe.get(k, x.transform)
		var neu: Node3D = alt if w == "stock" else kn.get("anb_blinker_%s__%s" % [k.right(2), w]); var t: Transform3D = _bau[k]
		t.origin += (neu.position if neu else (HECKBLINKER[bike] as Vector3) * Vector3(1 if k.ends_with("r") else -1, 1, 1)) - alt.position
		x.transform = t; _ruhe[k] = t; if has_meta("krumm"): (get_meta("krumm").ruhe as Dictionary).erase(k)

## Display am Lenkerrohr: bei einer Lenkererhoehung (Eintrag "hebt") kommt es mit dem ganzen Lenker nach oben
func _display_setzen(sf: String) -> void:
	var neu: Node3D = kn.get("ik_hand_l" + sf); var alt: Node3D = kn.get("ik_hand_l")
	var d := neu.position - alt.position if neu and alt and bool(Zub.eintrag(bike, "lenker", str(varianten.get("lenker", "stock"))).get("hebt", false)) else Vector3.ZERO
	for k: String in knoten("tacho") + ["speedo", "anb_tacho"]:
		if not kn.has(k) or not (k == "speedo" or k == "anb_tacho" or k.begins_with("tacho__") and k.get_slice_count("__") == 2): continue
		var x := kn[k] as Node3D
		if not _bau.has(k):
			if d == Vector3.ZERO: continue
			_bau[k] = _ruhe.get(k, x.transform)
		var t: Transform3D = _bau[k]; t.origin += d; x.transform = t; _ruhe[k] = t

## Windschutzscheibe an den Spiegelgewinden (Zubehoer mit folgt = "spiegel"): die Scheibe geht mit der Mitte beider Gewinde mit, die Stangen __l/__r bleiben mit dem Fuss am eigenen Gewinde
func _scheibe_setzen(sf: String) -> void:
	var vk := "verkleidung__" + str(varianten.get("verkleidung", "stock"))
	if str(Zub.eintrag(bike, "verkleidung", str(varianten.get("verkleidung", "stock"))).get("folgt", "")) != "spiegel": return
	var weg := {}
	for q: String in ["l", "r"]:
		var neu: Node3D = kn.get("anb_spiegel_" + q + sf); var alt: Node3D = kn.get("anb_spiegel_" + q); if neu == null or alt == null: return
		weg[q] = [alt.position, neu.position - alt.position]
	var mitte: Vector3 = (weg.l[1] + weg.r[1]) * .5
	for k: String in knoten("verkleidung"):
		var x := kn[k] as MeshInstance3D; if x == null or not (k == vk or k.begins_with(vk + "__")): continue
		if not _bau.has(k): _bau[k] = _ruhe.get(k, x.transform)
		var t: Transform3D = _bau[k]; t.origin += mitte
		if k.right(3) in ["__l", "__r"]:
			var w: Array = weg[k.right(1)]; var zv := x.mesh.get_aabb().position.z + .012; var l: float = (w[0] as Vector3).z - zv; var dx: float = (w[1] as Vector3).x - mitte.x
			if l > .02: t.basis.z.x += dx / l; t.origin.x -= dx * zv / l
		x.transform = t; _ruhe[k] = t

## Kleinere Raeder (17-Zoll-Supermoto): das ganze Moped steht h Meter tiefer, damit die Reifen den Boden beruehren (Eintrag "tief" im Zubehoer)
var _tief := 0.0
func tiefer(h: float) -> void:
	if model == null or is_equal_approx(h, _tief): return
	for c: Node in model.get_children():
		var n := String(c.name); if not c is Node3D or not _ruhe.has(n): continue
		var r := _ruhe[n] as Transform3D; r.origin.y += _tief - h; _ruhe[n] = r; (c as Node3D).position.y += _tief - h
	_tief = h

# ---------------------------------------------------------------- Farben und Material
static func _res(pfad: String) -> Resource:
	if not _teile.has(pfad): _teile[pfad] = load(pfad) if ResourceLoader.exists(pfad) else null
	return _teile[pfad]

func _shader(name_: String, werte: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = _res(SH + name_ + ".gdshader"); for k: String in werte: m.set_shader_parameter(k, werte[k])
	return m

func _material_bauen() -> void:
	var f := _res(ORT + "tex/material.png"); var dek := _res(ORT + "tex/dekor_%s.png" % bike)
	mats.teil = _shader("teil", {fein = f}); _palette({})
	mats.lack = _shader("lack", {fein = f, dekor = dek, dekor_an = 1.0 if dek else 0.0}); mats.lack2 = _shader("lack", {fein = f, dekor_an = 0.0})
	mats.licht_vorn = _shader("licht", {fein = f, spiegel = 1.0, schein = Color(1, .92, .78), kraft = 3.2}); mats.licht_hinten = _shader("licht", {fein = f, kraft = 2.3}); mats.blinker = _shader("licht", {fein = f, farbe = Color(1, .46, .04), schein = Color(1, .45, .05), kraft = 3.4, ringe = 1.0})
	mats.glas = _shader("glas", {fein = f})
	mats.tacho = Tacho.material(bike, _res); mats.schild = _shader("bild", {bild = _res(ORT + "tex/schild.png"), rauh = .32})
	mats.carbon = _shader("carbon", {fein = f})
	var u := StandardMaterial3D.new(); u.emission_enabled = true; u.emission_energy_multiplier = 6.0; mats.unterlicht = u

func _palette(aus: Dictionary) -> void:
	var a := PackedVector4Array(); var b := PackedVector4Array(); var c := PackedVector4Array(); var d := PackedVector4Array()
	for i in PALETTE.size():
		var p: Array = (aus.get(i, PALETTE[i]) as Array); var f := (p[0] as Color).srgb_to_linear()
		a.append(Vector4(f.r, f.g, f.b, p[1])); b.append(Vector4(p[2], p[3], p[4], p[5])); c.append(Vector4(p[6], p[7], p[8], p[9])); d.append(Vector4(p[10], p[11], p[12], p[13]))
	var m := mats.teil as ShaderMaterial; m.set_shader_parameter("pal_a", a); m.set_shader_parameter("pal_b", b); m.set_shader_parameter("pal_c", c); m.set_shader_parameter("pal_d", d)

var _farben := {}; var _dekor := ""
## Eintrag des Plastiksatzes, der alles Plastik ab Werk ersetzt (Beta), sonst {}
func _plastiksatz() -> Dictionary:
	var e := Zub.eintrag(bike, "verkleidung", str(varianten.get("verkleidung", ""))); return e if "plastik_" in e.get("aus", []) else {}
static func _col(v: Variant, sonst: String) -> Color:
	return v if v is Color else Color.from_string(str(v), Color(sonst))

## colors: lack, lack2, felge, sitz als "#rrggbb" oder Color; optional finish = "uni"|"metallic"|"perl"|"matt" (ohne Angabe: Silber/Gold automatisch metallic)
func farben(c: Dictionary) -> void:
	_farben = c; var satz := _plastiksatz()
	if bike in ["beta", "ninja", "r125", "fantic", "rieju"] and mats.has("lack"): (mats.lack as ShaderMaterial).set_shader_parameter("dekor_an", 1.0 if _dekor == "eigen" and satz.is_empty() else 0.0)   # Dekor des Besitzers nur am Startmoped mit dem Plastik ab Werk
	for k: String in ["lack", "lack2"]:
		if not mats.has(k): continue
		var f := _col(c.get(k, "#7a1f1c" if k == "lack" else "#b9bcc0"), "#7a1f1c"); var art := str(c.get("finish", "")) if k == "lack" else ""
		if k == "lack" and not satz.is_empty(): var sf: Variant = satz.get("farbe", "#17181a"); f = _col(sf[0] if sf is Array else sf, "#17181a"); art = "uni"      # Plastiksatz: alles Lackierte bekommt seine Farbe, sonst bliebe an Schwinge, Gabel und Zubehoer-Schutzblech die alte
		var m := mats[k] as ShaderMaterial; var grau := f.s < .12 and f.v > .42
		m.set_shader_parameter("farbe", f); m.set_shader_parameter("glimmer", 1.0 if art in ["metallic", "perl"] or (art == "" and grau and f.v < .93) else 0.0); m.set_shader_parameter("matt", 1.0 if art == "matt" else 0.0)
		m.set_shader_parameter("perl", .75 if art == "perl" else 0.0); m.set_shader_parameter("perlfarbe", Color.from_hsv(fposmod(f.h + .28, 1.0), minf(1.0, f.s + .25), clampf(f.v, .35, .8)))
		m.set_shader_parameter("dekor_dunkel", 1.0 if f.get_luminance() > .52 and not bike in ["s51", "s50", "s51e", "habicht", "fantic"] else 0.0)   # S-Reihe: Folie mit eigenem dunklen Schatten
	_felge_faerben()

func _felge_faerben() -> void:
	if not mats.has("teil"): return
	var aus := {}; var p: Array = PALETTE[9].duplicate(); var v := str(varianten.get("felgen", "stock")); var f := _col(_farben.get("felge", "#d0d0d0"), "#d0d0d0")
	match v:
		"schwarz": p = [Color(.045, .045, .048), .0, .22, 2, .05, 1.0, .06, .12, .8, .6, .0, .7, .0, .5]
		"gold": p = [Color(.90, .66, .27), 1.0, .24, 4, .10, 1.0, .06, .16, .7, .5, .0, .5, .05, .2]
		_:
			if f.s > .12 or f.v < .5: p[0] = f; p[1] = .35 if f.v > .2 else .0; p[2] = .25
			elif f.v > .87 and v == "stock": p[0] = f; p[1] = .0; p[2] = .24             # weiss lackierte Stahlraeder (SR50)
			elif v == "alu": p[2] = .27; p[0] = Color(.82, .82, .83)
	var zf: Variant = Zub.eintrag(bike, "felgen", v).get("felge"); if zf: p = PALETTE[9].duplicate(); p[0] = Color.from_string(str(zf[0]), Color.WHITE); p[1] = float(zf[1]); p[2] = float(zf[2])      # Serienrad in anderer Farbe
	aus[9] = p; var s: Array = PALETTE[8].duplicate(); s[0] = _col(_farben.get("sitz", "#171717"), "#171717"); (s[0] as Color).a = 1.0; aus[8] = s
	for k: Array in [["rahmen", 4], ["motor", 1], ["feder", 10]]:            # freiwillige Farben: Rahmen, Motorgehaeuse, Federn
		if str(_farben.get(k[0], "")) == "": continue
		var q: Array = PALETTE[k[1]].duplicate(); var c := _col(_farben[k[0]], "#141414"); q[0] = c
		if k[1] == 1 and (c.s > .12 or c.v < .5): q[1] = .15; q[2] = .38      # Motor lackiert statt roh
		aus[k[1]] = q
	_palette(aus); Zub.paletten(self)

const DESIGN_AB_WERK := {bt_des_kit2 = ["#c4101c", "#f2f2ee"], grau = ["#8b9094", "#f2f2ee"], rot = ["#c8141a", "#f2f2ee"], blau = ["#4fb9ee", "#e6f3fa"]}                 # Farbe 1 und 2, wie der Satz verkauft wird (sonst Weiss und Schwarz)
## Lackgestaltung ueber UV2: tex/design_<moped>_<variante>.png, sonst tex/design_<variante>.png (R = Farbe 1, G = Farbe 2, B = rau)
func _design(v: String, f: Variant) -> void:
	if not mats.has("lack"): return
	_dekor = v; farben(_farben)
	var m := mats.lack as ShaderMaterial; var t: Resource = null; if v != "ohne" and v != "stock": t = _res(ORT + "tex/design_%s_%s.png" % [bike, v]); if t == null: t = _res(ORT + "tex/design_%s.png" % v)
	m.set_shader_parameter("design", t); m.set_shader_parameter("design_an", 1.0 if t else 0.0); var d: Dictionary = f if f is Dictionary else {}
	var ab: Array = DESIGN_AB_WERK.get(v, ["#f0f0ec", "#141414"]); m.set_shader_parameter("design_f1", _col(d.get("farbe", ab[0]), ab[0])); m.set_shader_parameter("design_f2", _col(d.get("farbe2", ab[1]), ab[1]))

# ---------------------------------------------------------------- Zustand: Alter und Schmutz
## Beide 0..1. Vorgabe "gepflegt, wird gefahren". Gespeichert im Moped-Eintrag des Spielstands: pflege = {alter, schmutz}
const SONDE := preload("res://scripts/bike/moped_sonde.gd")
const PFLEGE := {alter = .30, schmutz = .35}
var alter := .30; var schmutz := .35
var _pfl_zeit := 0.0; var _pfl_bild := ""; var _pfl_neu := false
func zustand(alter_: float, schmutz_: float) -> void:
	alter = clampf(alter_, 0.0, 1.0); schmutz = clampf(schmutz_, 0.0, 1.0)
	for m: Material in mats.values(): if m is ShaderMaterial: (m as ShaderMaterial).set_shader_parameter("alter", alter); (m as ShaderMaterial).set_shader_parameter("schmutz", schmutz)
	var am: Variant = anbau.get("mats") if anbau else null
	if am is Dictionary: for m: Variant in (am as Dictionary).values(): if m is ShaderMaterial: (m as ShaderMaterial).set_shader_parameter("schmutz", schmutz)

## Eigenes Moped des Spielers? Dann der Eintrag im Spielstand (wird mitgespeichert), sonst null
func _eigener_eintrag() -> Variant:
	var g := get_node_or_null("/root/Game") if is_inside_tree() else null; if g == null or g.player == null or get_parent() != g.player: return null
	var k: Variant = get_parent().get("cfg"); if k is Dictionary and (k as Dictionary).get("leihe", false): return null          # Probefahrt: der Leihschmutz gehoert nicht aufs eigene Moped
	var b: Dictionary = g.state.get("bikes", {}); return b.get(bike) if str(g.state.get("current", "")) == bike else null

## Ohne Eintrag: Wrack und Rostlack alt, Laden und Neukauf sauber, gebraucht gekauft nach Zustand (Markt), sonst Vorgabe
func _pflege_vorgabe(cfg: Dictionary) -> Dictionary:
	if cfg.has("fehlt") or str(varianten.get("design", "")) == "rost": return {alter = .85, schmutz = .65}
	if cfg.get("leihe", false): return {alter = .08, schmutz = .05}
	var n: Node = get_parent()
	while n:
		var sk: Script = n.get_script(); if sk and sk.resource_path.ends_with("shop/showroom.gd"): return {alter = .05, schmutz = .03}
		n = n.get_parent()
	var g := get_node_or_null("/root/Game") if is_inside_tree() else null
	if g and bike != "s51" and is_same(g.state.get("bikes", {}).get(bike), cfg):
		var z := float(g.state.get("jobs", {}).get("markt", {}).get("zustand", {}).get("moped/" + bike, 1.0)); return {alter = clampf(1.0 - z * .95, .05, .9), schmutz = clampf(.9 - z * .87, .03, .6)}
	return PFLEGE

func _pflege_lesen(cfg: Dictionary) -> void:
	var p: Dictionary = cfg.get("pflege", {}); if p.is_empty(): p = _pflege_vorgabe(cfg)
	var bild := str(cfg.get("colors", {})) + str(cfg.get("parts", {})); var leihe := bool(cfg.get("leihe", false)); var c: Variant = null if leihe else _eigener_eintrag()
	if c is Dictionary and _pfl_bild.begins_with(bike + ":") and _pfl_bild != bike + ":" + bild:      # frisch lackiert oder umgebaut: dabei wird geputzt
		var farbe_neu := not _pfl_bild.begins_with(bike + ":" + str(cfg.get("colors", {}))); p = {alter = maxf(.10, alter - .12) if farbe_neu else alter, schmutz = minf(schmutz, .05 if farbe_neu else .14)}; (c as Dictionary).pflege = p
	_pfl_bild = "" if leihe else bike + ":" + bild; zustand(float(p.get("alter", PFLEGE.alter)), float(p.get("schmutz", PFLEGE.schmutz)))

## Dreck sammelt sich beim Fahren (Wiese, Schotter, nasse Strasse), Regen im Stand und bei langsamer Fahrt spuelt etwas ab. Reparatur in der Werkstatt = sauber
const DRECK := {grass = .0009, forest = .0012, dirt = .0016, gravel = .0011}                          ## je Meter
func _altern(st: Variant, dt: float) -> void:
	_pfl_zeit += dt; if _pfl_zeit < .5: return
	var z := _pfl_zeit; _pfl_zeit = 0.0; var c: Variant = _eigener_eintrag(); if not c is Dictionary: return
	if not _pfl_neu:
		_pfl_neu = true; if DisplayServer.get_name() != "headless" and get_node_or_null("Sonde") == null: var so: Node3D = SONDE.new(); so.name = "Sonde"; so.ziel = get_parent(); add_child(so)
		var v: Variant = get_parent().get("verschleiss")
		if v is Object and is_instance_valid(v) and (v as Object).has_signal("repariert"): (v as Object).connect("repariert", func(_s: Variant) -> void: putzen())
	var g := get_node_or_null("/root/Game"); var himmel: Variant = g.world.sys.get("sky") if g.world and g.world.get("sys") is Dictionary else null; var nass := himmel != null and str(himmel.get("weather")) in ["regen", "gewitter"]
	var weg := absf(float(st.speed)) * z; var s := schmutz; var stark := maxf(float(DRECK.get(str(st.surface_f), 0.0)) if st.contact_f else 0.0, float(DRECK.get(str(st.surface_r), 0.0)) if st.contact_r else 0.0)
	s += weg * (stark * (1.8 if nass else 1.0) + .000012 + (.00010 if nass and st.contact_r else 0.0)) * (1.0 - s)
	if nass: s -= z * .0022 * clampf(s - .22, 0.0, 1.0)
	var a := minf(.85, alter + weg * .0000012 + (.02 if bool(st.crashed) and not _war_sturz else 0.0)); _war_sturz = bool(st.crashed)
	alter = clampf(a, 0.0, 1.0); schmutz = clampf(s, 0.0, 1.0)                                            # laeuft immer mit, auch in winzigen Schritten
	if absf(schmutz - _pfl_zuletzt.y) > .0015 or absf(alter - _pfl_zuletzt.x) > .0015: _pfl_zuletzt = Vector2(alter, schmutz); zustand(alter, schmutz); (c as Dictionary).pflege = {alter = snappedf(alter, .00001), schmutz = snappedf(schmutz, .00001)}
var _pfl_zuletzt := Vector2(-1, -1)
var _war_sturz := false

func putzen(rest := .05) -> void:
	zustand(alter, minf(schmutz, rest)); var c: Variant = _eigener_eintrag(); if c is Dictionary: (c as Dictionary).pflege = {alter = alter, schmutz = schmutz}

# ---------------------------------------------------------------- Lampen
func _lichter() -> void:
	var h: Node3D = kn.get("light_head"); var t: Node3D = kn.get("light_tail")
	if h:
		lampe = SpotLight3D.new(); lampe.light_projector = _res(ORT + "tex/kegel.png") as Texture2D; lampe.spot_angle = 36.0; lampe.spot_range = 48.0; lampe.spot_attenuation = .75; lampe.spot_angle_attenuation = .25; lampe.light_color = Color(1, .93, .80)
		lampe.light_energy = 0.0; lampe.light_specular = .6; lampe.visible = false; lampe.shadow_enabled = false; lampe.distance_fade_enabled = true; lampe.distance_fade_begin = 90.0; lampe.distance_fade_length = 40.0; h.add_child(lampe); lampe.add_to_group("zt_lampe")          # Lichtschein: scripts/fx/lichthof.gd
	if t:
		ruecklicht = OmniLight3D.new(); ruecklicht.light_color = Color(1, .06, .03); ruecklicht.omni_range = 2.0; ruecklicht.light_specular = .12; ruecklicht.light_energy = 0.0; ruecklicht.visible = false; ruecklicht.distance_fade_enabled = true; ruecklicht.distance_fade_begin = 45.0; t.add_child(ruecklicht); ruecklicht.position.z = -.14
	unterboden = SpotLight3D.new(); unterboden.spot_range = 1.7; unterboden.spot_attenuation = 1.0; unterboden.spot_angle = 76.0; unterboden.spot_angle_attenuation = .7; unterboden.light_energy = 4.5; unterboden.position = Vector3(0, .33, .04); unterboden.rotation.x = -PI * .5; unterboden.visible = false;   # strahlt auf die Strasse, nicht durchs Moped nach oben
	unterboden.distance_fade_enabled = true; unterboden.distance_fade_begin = 50.0; model.add_child(unterboden)

func _licht_setzen(vorn: float, bremse: float) -> void:
	if is_equal_approx(vorn, _licht) and is_equal_approx(bremse, _brems): return
	_licht = vorn; _brems = bremse
	(mats.licht_vorn as ShaderMaterial).set_shader_parameter("an", vorn); (mats.glas as ShaderMaterial).set_shader_parameter("an", vorn); tacho.licht(vorn); (mats.teil as ShaderMaterial).set_shader_parameter("nachtlicht", vorn)
	(mats.licht_hinten as ShaderMaterial).set_shader_parameter("an", vorn * .38 + bremse * 1.4)
	if lampe: lampe.visible = vorn > .01; lampe.light_energy = vorn * (7.5 if varianten.get("scheinwerfer") == "stock" else 10.5); lampe.light_color = Color(1, .93, .80) if varianten.get("scheinwerfer") == "stock" else Color(.90, .95, 1.0); lampe.shadow_enabled = schatten_scheinwerfer
	if ruecklicht: ruecklicht.visible = vorn + bremse > .01 and varianten.get("ruecklicht", "stock") != "ohne"; ruecklicht.light_energy = vorn * .10 + bremse * .42

# ---------------------------------------------------------------- Bewegung
func update_state(st: Variant, dt: float) -> void:
	if st == null or model == null or not kn.has("steer"): return
	# Fremde Mopeds in der Ferne: ab 45 m 30-mal, ab 140 m 6-mal je Sekunde
	_fern_dt += dt; var ka := get_viewport().get_camera_3d() if is_inside_tree() else null
	if ka:
		var fe := ka.global_position.distance_squared_to(global_position)
		if fe > 2025.0 and _fern_dt < (.033 if fe < 19600.0 else .16): return
	dt = _fern_dt; _fern_dt = 0.0
	_t += dt
	_dreh("steer", Vector3.UP, -_bis_anschlag(float(st.steer)))
	if st.crashed or _lk_k > .001: _lenker_faellt(st, dt)
	var e := bool(st.elektro); var sf := clampf(float(st.susp_f), -.01, .14 if e else .16); var sr := clampf(float(st.susp_r), -.01, .17 if e else .14)
	if _r_vorn != Vector3.ZERO: _dreh("swing_f", Vector3.RIGHT, _schwenk(_r_vorn, sf))
	elif kn.has("fork_lower"): (kn.fork_lower as Node3D).position = (_ruhe.fork_lower as Transform3D).origin + Vector3(0, sf, 0)
	if absf(sf - _susp_alt) > .0004:
		_susp_alt = sf
		for k: String in mats: if k == "teil" or k.begins_with("teil@"): (mats[k] as ShaderMaterial).set_shader_parameter("susp", sf)      # auch farbige Zubehoerteile (Bremsleitung, Faltenbalg)
	_dreh("wheel_f", Vector3.RIGHT, -float(st.wheel_f)); _dreh("wheel_r", Vector3.RIGHT, -float(st.wheel_r))
	_dreh("swingarm", Vector3.RIGHT, _schwenk(_r_schwinge, sr)); _daempfer()
	tacho.update(st, dt)
	# Pedale, Kick, Schaltung, Staender, Rasten
	var lief := bool(st.engine_on); if lief and not _lief and not e and not bool(st.stufenlos): kick()
	_lief = lief
	if int(st.gear) != _gang: _schalt = -1.0 if int(st.gear) > _gang else 1.0; _gang = int(st.gear)
	_schalt = move_toward(_schalt, 0.0, dt * 6.0); _dreh("gear_lever", Vector3.RIGHT, sin(_schalt * PI) * .16)
	_dreh("brake_pedal", Vector3.RIGHT, -float(st.brake_r) * .14)
	if _kick > 0.0: _kick = maxf(0.0, _kick - dt / .55)
	if kick_w > -5.0: _kick = 0.0          # der Fahrer hat den Fuss drauf (rider.gd _antreten)
	else: _dreh("kickstarter", Vector3.RIGHT, _kick_ri() * sin(pow(1.0 - _kick, .7) * PI) * 1.05 if _kick > 0.0 else 0.0)
	parken(not lief and absf(float(st.speed)) < .4 and not besetzt)
	_klappen(dt); if anbau and anbau.has_method("update_state"): anbau.update_state(st, dt)
	_gluehen(st, dt); _altern(st, dt)
	# Licht
	_licht_setzen(1.0 if bool(st.headlight) else 0.0, 1.0 if bool(st.brake_light) else 0.0)
	var blk := 1.0 if bool(st.crashed) and fmod(_t, .8) < .42 else 0.0
	if blk != _blk_alt: _blk_alt = blk; (mats.blinker as ShaderMaterial).set_shader_parameter("an", blk)
	# Motor schuettelt: im Leerlauf sichtbar, oben fein
	_phase += float(st.rpm) / 60.0 * TAU * dt
	var amp := 0.0 if not lief or e else lerpf(.0011, .00035, clampf((float(st.rpm) - 1000.0) / 4500.0, 0, 1))
	model.position = Vector3(sin(_phase * .97 + _t * 41.0) * amp * .45, absf(sin(_phase)) * amp, sin(_phase * 1.03 + 1.3) * amp * .5); model.rotation.z = sin(_phase + _t * 23.0) * amp * .9
	for k: String in ["spiegel__stock", "spiegel__sport", "spiegel__sport__r"]: if kn.has(k) and (kn[k] as Node3D).visible: _dreh(k, Vector3(.7, .2, .7), sin(_phase * 1.01) * amp * 9.0)

var _fern_dt := 0.0; var _susp_alt := -9.0
## Kruemmer heizt sich bei Vollast auf und kuehlt langsam ab
func _gluehen(st: Variant, dt: float) -> void:
	var ziel := 0.0; if bool(st.engine_on) and not bool(st.elektro): ziel = clampf(float(st.load) * smoothstep(.45, .95, float(st.rpm) / maxf(float(st.rpm_max), 1000.0)) * 1.15 + float(st.nitro) * .35, 0.0, 1.0)
	var war := _glut; _glut = lerpf(_glut, ziel, 1.0 - exp(-dt * (.22 if ziel > _glut else .13)))
	if (war > .06) != (_glut > .06): _glut_zeigen()
	if _glut > .06 and _glut_mat: _glut_mat.set_shader_parameter("kraft", _glut)

func _glut_zeigen() -> void:
	for k: String in knoten("kruemmer"):
		if not k.begins_with("kruemmer__"): continue
		var m := kn[k] as MeshInstance3D; if m == null: continue
		if _glut <= .06 or not m.visible: m.material_overlay = null; continue
		if _glut_mat == null: _glut_mat = _shader("glut", {})
		var a: Node3D = kn.get("auslass"); if a and a.get_parent() == m.get_parent(): _glut_mat.set_shader_parameter("mitte", m.transform.affine_inverse() * a.position)
		_glut_mat.set_shader_parameter("kraft", _glut); m.material_overlay = _glut_mat

## Nach einem Sturz haelt keiner mehr den Lenker: Das Vorderrad klappt zur Seite, auf der es liegt, und nach einem harten Schlag steht die Gabel schief.
## Hebt er das Moped auf, biegt er sie dabei gerade
var _lk_k := 0.0; var _lk_s := 0.0; var _lk_b := 0.0
func _lenker_faellt(st: Variant, dt: float) -> void:
	var x: Vector3 = (st.transform as Transform3D).basis.x.normalized(); var liegt := smoothstep(.30, .75, absf(x.y)) if st.crashed else 0.0
	if _lk_k <= .001 and _lk_b == 0.0: _lk_s = signf(x.y); _lk_b = clampf((st.velocity as Vector3).length() / 14.0, 0.0, 1.0) * .085 + .0001
	if liegt > 0.0: _lk_s = lerpf(_lk_s, signf(x.y), 1.0 - exp(-dt * 7.0))
	_lk_k = lerpf(_lk_k, liegt, 1.0 - exp(-dt * (9.0 if liegt > _lk_k else 5.0)))
	if not st.crashed and _lk_k < .004: _lk_k = 0.0; _lk_b = 0.0
	var k: Node3D = kn.get("steer"); if k: var w := _bis_anschlag(float(st.steer)); k.basis = k.basis * Basis(Vector3.UP, clampf(_lk_s * _lk_k * .55 - w, -_anschlag, _anschlag) + w) * Basis(Vector3.BACK, _lk_b * _lk_k * signf(_lk_s)) * Basis(Vector3.RIGHT, _lk_b * _lk_k * .6)

## LENKANSCHLAG, nur im Bild (rad): weiter dreht sich der Lenker nicht, sonst gingen Schalter, Griffe und Zuege in Tank und Tacho. Gemessen mit dev/teile_stoss.gd: der letzte Winkel, bei dem noch nichts anstoesst. "moped/lenker" geht vor "moped"
const ANSCHLAG := {"s51": .58, "s51/len_stummel": .48, "s51e/len_stummel": .48, "ninja": .52, "ninja/ni_len_race": .36, "r125": .50}
var _anschlag := .62
## Bis 70 % genau der gerechnete Winkel, danach weich an den Anschlag. So weit lenkt man nur im Schritttempo
func _bis_anschlag(w: float) -> float:
	var a := absf(w); var ab := _anschlag * .7; if a <= ab: return w
	var r := _anschlag - ab; return signf(w) * (ab + r * tanh((a - ab) / r))

func _dreh(n: String, achse: Vector3, w: float) -> void:
	var k: Node3D = kn.get(n); if k: k.basis = (_ruhe[n] as Transform3D).basis * Basis(achse.normalized(), w)

var _blk_alt := -1.0
## Schwingenwinkel um die lokale X-Achse, damit das Achsende (r ab Lager) um hub steigt
static func _schwenk(r: Vector3, hub: float) -> float:
	var R := Vector2(r.z, r.y).length(); if R < .001: return 0.0
	var a := asin(clampf((r.y + hub) / R, -.95, .95)); if r.z < 0.0: a = (PI if r.y >= 0.0 else -PI) - a
	return atan2(r.y, r.z) - a

func _daempfer() -> void:
	for q: String in _dv: _federbein("daempfer_f__" + q, _dv[q], kn.swing_f as Node3D)
	var v := str(varianten.get("daempfer", "stock")); if not _d.has(v) or not kn.has("swingarm"): return
	_federbein("daempfer__" + v, _d[v], kn.swingarm as Node3D)

func _federbein(n: String, d: Dictionary, schwinge: Node3D) -> void:
	var o: Node3D = kn[n]; var r := o.position - schwinge.transform * (d.unten as Vector3); r.x = 0; var L := r.length()
	var y := r / L; o.basis = Basis(Vector3.RIGHT, y, Vector3.RIGHT.cross(y)); (kn[n + "__u"] as Node3D).position = Vector3(0, -L, 0)
	(kn[n + "__f"] as Node3D).scale = Vector3(1, clampf((float(d.f) + L - float(d.L)) / float(d.f), .3, 1.2), 1)

func _klappen(dt: float) -> void:
	_staender = move_toward(_staender, _staender_ziel, dt * 2.6)
	_dreh("kickstand", Vector3.RIGHT, -(1.0 - smoothstep(0, 1, _staender)) * 1.33)                 # die Fussrasten hinten bleiben eingeklappt, so stehen sie im Modell

func parken(an: bool) -> void: _staender_ziel = 1.0 if an else 0.0
func kick() -> void: _kick = 1.0
var kick_w := -9.0
var besetzt := false                     ## rider.gd: einer sitzt drauf und hat die Fuesse unten, dann bleibt der Staender eingeklappt
## Der Tritt geht immer nach unten: zeigt der Hebel nach hinten, dreht er andersherum als vorn
func _kick_ri() -> float: var k: Node3D = kn.get("kickstarter"); return 1.0 if k is MeshInstance3D and k.mesh and k.mesh.get_aabb().get_center().z > 0.0 else -1.0
## Licht ohne Physik schalten (Garage)
func licht(an: bool) -> void: _licht_setzen(1.0 if an else 0.0, 0.0)

func marker(name_: String) -> Node3D:
	if name_ == "speedo" and is_instance_valid(tacho.blick): return tacho.blick              # Kameraziel, siehe tacho_moped.gd BLICK. Der Tacho selbst: kn.speedo
	for s: String in ["lenker", "auspuff", "kruemmer", "sitzbank", "kotfluegel", "fussrasten"]:
		var k := name_ + "__" + str(varianten.get(s, "")); if kn.has(k): return kn[k]
	var b := name_ + "__" + str(varianten.get("kotfluegel", "")).trim_prefix("kot_"); if name_ == "anb_kennzeichen" and kn.has(b): return kn[b]          # das Enduroblech hat ein eigenes Modell (kot_enduro), die Marke heisst weiter __enduro
	return kn.get(name_)

func fokus(slot: String) -> Dictionary:
	var f: Array = Y_FOKUS[slot] if bike == "r125" and Y_FOKUS.has(slot) else N_FOKUS[slot] if bike == "ninja" and N_FOKUS.has(slot) else J_FOKUS[slot] if bike == "jet" and J_FOKUS.has(slot) else B_FOKUS[slot] if bike == "beta" and B_FOKUS.has(slot) else E_FOKUS[slot] if bike == "eride" and E_FOKUS.has(slot) else FOKUS.get(slot, E_FOKUS.get(slot, [Vector3(0, .55, 0), 2.4, 1])); return {pos = f[0], dist = f[1], seite = f[2]}
