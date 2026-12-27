extends Node3D
## GRUNDKLASSE fuer die Freunde (Maxi, Mert, Fabian, Najib). Eine Datei je Freund: life/freund_<wer>.gd, der Kern (life/freunde.gd) findet sie von selbst.
##   kern = life/freunde.gd · wer = "maxi" · name_ = "Maxi" · saetze = {lage: [Saetze]} (gezogen ueber kern.satz(wer, lage))
## Der Kern ruft:
##   bereit()                 einmal nach dem Einhaengen (kern, wer, name_ stehen)
##   ort() / da()             Wo er ist (Welt) und ob es ihn gerade gibt (Uhrzeit usw.). Danach richtet sich das Laden
##   laden() / entladen()     unter 250 m Modelle holen, ab 300 m (oder da() == false) wieder abgeben. geladen setzt der Kern
##   takt(dt)                 geladen: jedes Bild. Sonst alle halbe Sekunde (dt = vergangene Zeit), damit Uhren weiterlaufen
##   wunsch(spieler, art, w)  nur beim Gastgeber (allein: man selbst): ein Spieler moechte etwas. Werte pruefen, sie kommen aus dem Netz
##   zustand() -> Dictionary  alles, was ein spaet dazugekommener Spieler wissen muss (klein, nur Zahlen, Woerter, Listen)
##   nimm(d)                  neuer Zustand, auf JEDEM Rechner, auch beim Gastgeber und allein. Zweimal dasselbe darf nicht schaden
##   aufraeumen()             zurueck ins Hauptmenue oder neues Spiel: alles auf Anfang
var kern: Node3D; var wer := ""; var name_ := ""; var saetze := {}; var geladen := false
func bereit() -> void: pass
func ort() -> Vector3: return global_position
func da() -> bool: return true
func laden() -> void: pass
func entladen() -> void: pass
func takt(_dt: float) -> void: pass
func wunsch(_spieler: int, _art: String, _wert: Variant) -> void: pass
func zustand() -> Dictionary: return {}
func nimm(_d: Dictionary) -> void: pass
func aufraeumen() -> void: pass
## Kurzformen
func fach() -> Dictionary: return kern.fach(wer)
func sagt(lage: String, sek := 3.0) -> void: kern.sag(wer, kern.satz(wer, lage), sek)
