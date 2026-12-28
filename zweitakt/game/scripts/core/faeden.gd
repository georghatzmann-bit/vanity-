extends RefCounted
## NEBENFAEDEN sauber einsammeln, auch beim Beenden mitten in der Arbeit.
## Manche Arbeit im Hintergrund fragt zwischendurch beim Hauptfaden nach (Netze vom Grafikserver holen: SurfaceTool.append_from, Mesh.surface_get_arrays).
## Wartet der Hauptfaden dann einfach auf das Ende der Arbeit, warten beide fuer immer aufeinander: Das Spiel laesst sich nicht mehr schliessen.
##   warte(nr)     wartet auf einen Auftrag des WorkerThreadPool und beantwortet dabei die Fragen an den Grafikserver
## Es reicht nicht, das nur bei der Arbeit zu tun, die nachfragt: Auf Rechnern mit wenigen Kernen gibt es fuer Hintergrundarbeit genau EINEN Platz. Backt der Laden dort gerade ein Moped
## und wartet der Hauptfaden auf etwas, das dahinter ansteht (Karte, Motorklang, Boden), kommt keiner mehr dran: Bild steht, fuer immer. Darum wartet das ganze Spiel nur noch ueber
## warte(), nie direkt mit WorkerThreadPool.wait_for_task_completion (tools/falle.py passt darauf auf, dev/test_faeden.gd stellt den Fall nach).
## Regel: Wer so eine Arbeit startet, merkt sich ihre Nummer, gibt ihr einen Schalter zum Abbrechen mit und ruft warte() in _exit_tree() auf.
static func warte(nr: int) -> void:
	if nr < 0: return
	var haupt := OS.get_thread_caller_id() == OS.get_main_thread_id()
	while not WorkerThreadPool.is_task_completed(nr):
		if haupt: RenderingServer.force_sync()
		OS.delay_usec(200)
	WorkerThreadPool.wait_for_task_completion(nr)
