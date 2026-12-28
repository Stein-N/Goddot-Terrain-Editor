extends SceneTree
## Fasst Messwerte vom Tablet zusammen: je Werkzeug, was ein Bild kostet und woran es haengt.
## Aufruf: godot --headless --path . --script res://entwicklung/messung_zeigen.gd [-- <Datei>], sonst die neueste.

const Empfang := preload("messung_empfang.gd")


func _init() -> void:
	var wege := OS.get_cmdline_user_args()
	var datei := wege[0] if wege else neueste(Empfang.ORDNER)
	if datei.is_empty() or not FileAccess.file_exists(datei):
		printerr("Es gibt noch keine Messwerte.")
		quit(1)
		return
	print(datei, "\n", bericht(FileAccess.get_file_as_string(datei)))
	quit()


static func neueste(ordner: String) -> String:
	var namen := Array(DirAccess.get_files_at(ordner) if DirAccess.dir_exists_absolute(ordner) else PackedStringArray()).filter(func(n: String) -> bool: return n.ends_with(".jsonl"))
	namen.sort_custom(func(a: String, b: String) -> bool: return FileAccess.get_modified_time(ordner.path_join(a)) < FileAccess.get_modified_time(ordner.path_join(b)))
	return ordner.path_join(namen[-1]) if namen else ""


static func bericht(text: String) -> String:
	var aus := PackedStringArray()
	var gruppen := {}
	for zeile in text.split("\n", false):
		var z: Variant = JSON.parse_string(zeile)
		if not z is Dictionary:
			continue
		if z.art == "geraet":
			z.erase("art")
			aus.append(", ".join(z.keys().map(func(k: String) -> String: return "%s %s" % [k, z[k]])))
			continue
		var g: Dictionary = gruppen.get_or_add(z.zustand, { bilder = 0, verpasst = 0.0, laengst = 0.0, p95 = 0.0, teile = {}, schaerfe = 9.0, aufrufe = 0.0, dreiecke = 0.0, speicher = 0.0, schlimm = {} })
		var n: float = z.bilder
		for was: String in ["bild", "skript", "zeichnen", "server", "grafik"]:
			if z.has(was): # Server und Grafikchip messen nur in manchen Fenstern.
				g[was] = g.get(was, 0.0) + z[was][0] * n
				g[was + "_n"] = g.get(was + "_n", 0.0) + n
		for was: String in z.teile:
			var t: Array = g.teile.get_or_add(was, [0.0, 0.0])
			t[0] += z.teile[was][0] * n
			t[1] = maxf(t[1], z.teile[was][1])
		g.bilder += n
		g.verpasst += z.verpasst
		g.p95 = maxf(g.p95, z.bild[1])
		g.schaerfe = minf(g.schaerfe, z.schaerfe)
		for paar: Array in [["aufrufe", "aufrufe"], ["dreiecke", "dreiecke"], ["speicher", "grafikspeicher"]]:
			g[paar[0]] = maxf(g[paar[0]], z[paar[1]])
		if z.laengstes.bild > g.laengst:
			g.laengst = z.laengstes.bild
			g.schlimm = z.laengstes
	aus.append("\nMillisekunden je Bild. Zeichnen ist, was Godot danach braucht, samt Warten auf den Grafikchip. Grafik 0 heisst: hier nicht gemessen.")
	aus.append("%-18s %6s %6s %8s %6s %7s %7s %8s %7s %7s %8s %8s %6s  %s" % ["Zustand", "Bilder", "Bild/s", "verpasst", "Mittel", "p95", "laengst", "Skript", "Zeichn.", "Grafik", "Schaerfe", "Aufrufe", "MB", "haengt an"])
	for name_: String in gruppen:
		var g: Dictionary = gruppen[name_]
		var m := {}
		for was: String in ["bild", "skript", "zeichnen", "server", "grafik"]:
			m[was] = g.get(was, 0.0) / maxf(g.get(was + "_n", 0.0), 1.0)
		aus.append("%-18s %6d %6.1f %7.0f%% %6.1f %7.1f %7.1f %8.1f %7.1f %7.1f %8.2f %8d %6d  %s" % [name_, g.bilder, 1000.0 / m.bild, 100.0 * g.verpasst / g.bilder, m.bild, g.p95, g.laengst, m.skript, m.zeichnen, m.grafik, g.schaerfe, g.aufrufe, g.speicher, woran(m, g.verpasst / g.bilder)])
	aus.append("\nTeile der Rechenzeit, Mittel je Bild und laengstes:")
	for name_: String in gruppen:
		var g: Dictionary = gruppen[name_]
		var teile: Array = g.teile.keys().filter(func(t: String) -> bool: return g.teile[t][0] / g.bilder >= 0.05 or g.teile[t][1] >= 2.0)
		teile.sort_custom(func(a: String, b: String) -> bool: return g.teile[a][0] > g.teile[b][0])
		aus.append("  %-18s %s" % [name_, ", ".join(teile.map(func(t: String) -> String: return "%s %.1f / %.1f" % [t, g.teile[t][0] / g.bilder, g.teile[t][1]]))])
		aus.append("  %-18s laengstes Bild: %s" % ["", JSON.stringify(g.schlimm)])
	return "\n".join(aus)


## Was die Bildzahl begrenzt.
static func woran(m: Dictionary, verpasst := 0.0) -> String:
	if m.bild < 18.5 and verpasst < 0.05:
		return "nichts"
	# Wer den Takt des Bildschirms knapp verfehlt, wartet auf den naechsten. Darum zaehlt der groesste Posten, nicht sein Anteil.
	if m.server <= 0.0 and m.grafik <= 0.0: # Dann steckt beides im Zeichnen.
		return "Rechenzeit" if m.skript >= m.zeichnen else "Zeichnen"
	var posten := { "Rechenzeit" = m.skript, "Zeichenaufrufe" = m.server, "Grafikchip" = m.grafik if m.grafik > 0.0 else m.zeichnen - m.server }
	var groesster: String = posten.keys().reduce(func(a: String, b: String) -> String: return a if posten[a] >= posten[b] else b)
	return groesster if posten[groesster] > 2.0 else "unklar, nichts davon braucht lange"
