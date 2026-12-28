extends "res://scripts/bike/bike_state.gd"
## Momentaufnahme eines Vierrads (Rocks). Alles aus bike_state.gd gilt weiter: *_f = Mitte der Vorderachse, *_r = Mitte der Hinterachse.
## Dazu hier je Rad, Reihenfolge immer vorn links, vorn rechts, hinten links, hinten rechts.
var hub := PackedFloat32Array([0, 0, 0, 0])          ## m, wie weit das Rad gegenueber der Ruhelage hoch (+) oder runter (-) steht: Knoten feder_* um so viel in y verschieben
var dreh := PackedFloat32Array([0, 0, 0, 0])         ## rad, Raddrehwinkel (wie wheel_f): Knoten wheel_* um -dreh um die x-Achse
var lenk_l := 0.0                                    ## rad, Einschlag linkes / rechtes Vorderrad, + = rechts: Knoten steer_* um -lenk um die y-Achse
var lenk_r := 0.0
var lenkrad := 0.0                                   ## rad, Drehung des Lenkrads, + = rechts
var boden := [false, false, false, false]            ## Rad hat Kontakt
var ort := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])      ## Aufstandspunkte Welt (Reifenspuren)
var quer := PackedFloat32Array([0, 0, 0, 0])         ## m/s, seitliches Rutschen je Rad (Spuren, Quietschen)
var schlupf := PackedFloat32Array([0, 0, 0, 0])      ## m/s, Durchdrehen (+) oder Blockieren (-) je Rad
var last := PackedFloat32Array([0, 0, 0, 0])         ## N, Radlast
var rueckwaerts := false                             ## Fahrstufe R
var handbremse := 0.0                                ## 0..1
var zweirad := false                                 ## faehrt gerade auf zwei Raedern
var blinker := 0                                     ## -1 links, 0 aus, 1 rechts, 2 beide
var tuer_l := 0.0; var tuer_r := 0.0                 ## 0..1, wie weit die Tuer aufgehen soll (nur fuer die Mitspieler, das Modell weiss es selbst)
var steigt := 0                                      ## 0 sitzt oder ist weg, 1 steigt aus, 2 steigt ein (Fahrer)
var beulen := 0.0                                    ## 0 heil .. 1 rundum verbeult
