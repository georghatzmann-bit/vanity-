"""Yamaha YZF-R125, Modell 2025, Icon Blue, Serie: gemeinsame Masse der drei Bauer Technik, vorn, hinten (Beschreibung: uebergabe/r125_soll.md).
mm, x rechts, y vorn, z oben, Nullpunkt am Boden mitten zwischen den Raedern. BAULAGE = Fotolage (steht auf den Raedern, ohne Fahrer) = Federung 0 im Spiel, genau so gehoert das GLB gebaut.
Alle Punkte und Linien = rechte Seite (x > 0) oder Mitte, links gespiegelt. Namen mit _L sind nur links vorhanden oder links anders (x negativ).
Diese Datei nur lesen. Wer einen Wert aendern muss, sagt es den anderen beiden, sonst passen die Nahtstellen N1 bis N20 nicht."""
import math,numpy as np
# --- Raeder
AF=(0,662.5,295.);AR=(0,-662.5,311.)            # Achsmitten (Radstand 1325)
RF,RR=295.,311.;BF,BR=108,142                     # Reifen 100/80-17 und 140/70-17: Aussenradius, Breite am Foto
FELGE_HORN,FELGE_INNEN=230,196                    # Radien
# 6 Y-Speichen je Rad, Mitten alle 60 Grad (0 = vorn, 90 = oben). Arme laufen gerade: seitlicher Abstand von der Mittellinie = steig*(r-knoten). Gemessen an 4 Radbildern, +-0,3 Grad
SPEICHEN_V=dict(mitte=25.4,knoten=78,steig=.407,breite_innen=13,breite_aussen=5.5)
SPEICHEN_H=dict(mitte=41.6,knoten=66,steig=.395,breite_innen=11,breite_aussen=8.5)
SCHEIBE_V=(-1,146,62);SCHEIBE_H=(1,110,78)        # Seite (nur EINE Scheibe je Rad), Radius, |x| der Ebene
ZAEHNE=(14,52);TEILUNG=12.7;KETTE_X=-93           # Ritzel/Kettenrad, Kette 428 mit 130 Gliedern, links
KETTENRAD=(-93,-662.5,311.);RITZEL=(-93,-62,380)
# --- Lenkung und Gabel
LENKWINKEL=24.5                                   # Grad aus der Senkrechten in Baulage (Werk 26 mit anderer Bezugslage; Nachlauf 95 stimmt)
GABEL_X=95;NEIG=.4554
def gabel_y(z):return 789.6-NEIG*z                # y der Rohrmitte in Hoehe z
def achse_y(z):return 757.5-NEIG*z                # y der Lenkachse in Hoehe z (29 hinter den Rohren)
LK_OBEN=(0,370.4,850);LK_UNTEN=(0,422.8,735)      # Lenkkopf am Rahmen
BR_OBEN_Z,BR_UNTEN_Z=872,712                      # obere und untere Bruecke, z auf der Lenkachse
KAPPE=(95,382,895)                                # Gabelkappe oben (Alu, Sechskant)
GOLD_BIS_Z=489;CHROM_BIS_Z=369                    # goldenes Aussenrohr (Durchmesser 50, unten Bund 56), darunter Standrohr 41, darunter schwarzer Fuss
EINFEDERN,AUSFEDERN=100,30                       # mm entlang der Gabel ab Baulage (Werk 130 gesamt, Aufteilung geschaetzt); hinten 85 / 25 an der Achse
LENK_MAX=30                                       # Grad, zum Pruefen auf Beruehrung (Werk nennt nichts)
# --- Marker (Knoten siehe Blatt, Abschnitt 5)
IK_SEAT=(0,-300,805);IK_PASS_SEAT=(0,-690,955);IK_HAND=(300,337,890);IK_FOOT=(225,-289,362);IK_PASS_FOOT=(200,-545,540);IK_PASS_HAND=(95,-760,945)
LICHT_VORN=(0,730,779);LICHT_HINTEN=(0,-885,918);KENNZEICHEN=(0,-1012,668);TACHO=(0,540,896);CAM_FP=(0,-150,1330)
ANZEIGE=dict(mitte=(0,543,897),breite=150,hoehe=78,kippen=39)   # Glasflaeche zum Fahrer, Oberkante nach vorn gekippt (Grad aus der Senkrechten)
# --- Motor, Kuehler, Auspuff (Lage der Deckel vom Foto, Rest nach Einbau gerechnet, +-20)
KURBEL=(0,72,372);ZYL_OBEN=(0,150,560);AUSLASS=(0,205,520);MOTOR_UNTEN_Z=212
KUPPLUNGSDECKEL=(141,-33,392);KUPPLUNGSDECKEL_R=57;PUMPENDECKEL=(150,94,326);PUMPENDECKEL_R=36
KUEHLER=dict(mitte=(0,350,585),breite=230,hoehe=190,tiefe=26,neigung=18)   # Oberkante nach VORN geneigt (Grad), sonst schlaegt das eingefederte Rad an
KRUEMMER=[(0,205,520,17),(0,262,498,17),(8,300,445,17),(16,303,380,17),(24,278,310,18),(34,222,252,20),(42,150,222,30),(45,90,216,44),(48,-90,216,44),(62,-150,216,30),(88,-200,222,24),(118,-260,240,24),(150,-320,268,24)]
KAT=((-20,-160,178),(120,130,254))                # schwarzer Kasten unter dem Motor, Ecken
TOPF_ACHSE=[(150,-330,285),(195,-450,344),(222,-560,388),(236,-680,428),(240,-742,449)]
FLANSCH=(150,-330,285);AUSLASS_ENDE=(231,-745,449)
FEDERBEIN_OBEN=(0,-190,520);FEDERBEIN_UNTEN=(0,-235,262);UMLENKUNG=(0,-190,245)
RAHMENHOLM=[(45,372,800),(88,262,705),(122,95,628),(134,-42,584),(138,-92,540),(138,-163,450),(138,-152,360),(134,-128,250)]   # Mitte des Deltabox-Holms rechts, Querschnitt rund 34 breit, 80 hoch, unten 55
HECKRAHMEN=[(60,-60,700),(70,-330,725),(62,-560,775),(48,-760,862)]
STAENDER_L=(-140,-88,219);STAENDER_FUSS_L=(-168,-303,222)       # Foto zeigt ihn EINGEKLAPPT, ausklappen nach unten vorn aussen
FLANKE_BREITE=np.array([[721, 243], [701, 241], [678, 240], [639, 235], [600, 232], [561, 227], [530, 226], [491, 213], [460, 202], [429, 193], [390, 185], [351, 178], [319, 173], [288, 164], [254, 151], [229, 136], [210, 112], [201, 89]],float)                  # z, groesste halbe Breite der Verkleidung (Vorderansicht)
# --- Einzelpunkte
PUNKTE={
 'achsmutter_h_l':(-140, -659, 313),
 'achsmutter_h_r':(142, -662, 314),
 'anzeige_mitte':(0, 543, 897),
 'behaelter_bremse_v':(148, 433, 955),
 'behaelter_hinten_oben':(123, -323, 601),
 'behaelter_hinten_unten':(119, -327, 545),
 'blinker_h_fuss':(112, -960, 774),
 'blinker_h_spitze':(178, -978, 774),
 'blinker_v_fuss':(223, 400, 562),
 'blinker_v_spitze':(327, 428, 558),
 'fersenblech_spitze':(142, -375, 483),
 'flanke_ende_u_l':(-172, -93, 295),
 'fussbremse_tritt':(203, -150, 298),
 'fussbremse_vorn':(179, -140, 292),
 'gabel_chrom_unten':(106, 615, 369),
 'gabel_fuss_r':(120, 660, 296),
 'gabel_gold_unten':(107, 568, 489),
 'griff_ende':(349, 306, 879),
 'griff_innen':(250, 368, 901),
 'halter_unten':(0, -1027, 605),
 'hebelkugel_l':(-351, 433, 859),
 'hebelkugel_r':(347, 421, 841),
 'heck_spitze':(0, -921, 979),
 'kanzel_schraube_1':(141, 411, 1068),
 'kanzel_schraube_2':(128, 483, 1037),
 'kanzel_schraube_3':(111, 552, 1006),
 'ketten_glied_vorn':(-124, -220, 404),
 'kettenrad_mitte':(-137, -661, 312),
 'kinn':(46, 774, 717),
 'kotfl_schraube_o':(118, 655, 464),
 'kotfl_schraube_u':(118, 676, 419),
 'lampe_mitte':(0, 728, 779),
 'motordeckel_r_mitte':(141, -32, 392),
 'motorschraube_l':(-123, -56, 422),
 'nase_spitze':(0, 758, 811),
 'nehmerdeckel_mitte':(150, 95, 326),
 'nehmerdeckel_schr_h':(147, 70, 303),
 'nehmerdeckel_schr_o':(147, 95, 360),
 'nehmerdeckel_schr_v':(147, 121, 306),
 'platte_l_auge_oben':(-132, -220, 371),
 'platte_l_auge_unten':(-134, -198, 314),
 'rahmen_knick_h':(-124, -216, 420),
 'rahmenschraube_deckel':(145, 90, 703),
 'raste_l_ende':(-268, -291, 357),
 'raste_l_fuehler':(-279, -300, 321),
 'raste_l_gelenk':(-175, -294, 350),
 'raste_r_ende':(268, -289, 361),
 'raste_r_gelenk':(179, -288, 351),
 'raste_r_stift_unten':(275, -299, 321),
 'rastenplatte_o':(134, -219, 371),
 'rastenplatte_schr':(152, -287, 404),
 'rastenplatte_topf':(179, -452, 425),
 'rastenplatte_u':(135, -196, 313),
 'reflektor_v':(150, 598, 411),
 'schalthebel_kugel':(-153, -302, 298),
 'schalthebel_tritt':(-232, -155, 291),
 'schaltstange_vorn':(-146, -61, 257),
 'scheibe_oben':(0, 464, 1150),
 'schr_flanke1':(119, -67, 507),
 'schr_flanke_u_l':(-160, 4, 289),
 'schr_flanke_u_r':(155, 1, 252),
 'schr_platte':(121, -179, 545),
 'schutzblech_ecke':(109, 667, 525),
 'schutzblech_lasche_unten':(129, 685, 349),
 'schutzblech_ohr':(126, 668, 549),
 'schutzblech_scheitel':(-2, 696, 617),
 'schutzblech_spitze':(1, 824, 571),
 'schwinge_achse_l':(-138, -126, 364),
 'schwingenbolzen':(139, -127, 364),
 'sozius_halter_o':(125, -429, 665),
 'sozius_halter_v':(105, -363, 624),
 'sozius_raste_gelenk':(194, -508, 521),
 'sozius_raste_spitze':(190, -564, 591),
 'spiegel_fuss_schraube':(97, 650, 953),
 'spritzschutz_spitze':(-101, -776, 446),
 'staender_ende':(-169, -304, 222),
 'staender_feder_h':(-144, -204, 228),
 'staender_feder_v':(-143, -115, 234),
 'staender_gelenk':(-141, -88, 219),
 'tankplakette':(150, 148, 893),
 'tankschraube_v':(78, 266, 840),
 'topf_auslass':(231, -745, 449),
 'topf_fuge_oben':(217, -445, 411),
 'topf_fuge_unten':(219, -451, 277),
 'topf_haube_oben_hinten':(247, -670, 508),
 'topf_haube_schraube':(133, -213, 235),
 'topf_haube_vorn_unten':(134, -188, 230),
 'topf_loch1':(230, -621, 487),
 'topf_loch2':(217, -481, 429),
}
# --- Linien (jede Ecke gemessen, Reihenfolge wie im Blatt)
LINIEN={
 'kanzel_umriss':[[128, 387, 1083], [153, 377, 1074], [180, 372, 1060], [180, 385, 1044], [179, 408, 1028], [170, 464, 1014], [157, 508, 1001], [158, 533, 990], [159, 552, 980], [164, 564, 963], [169, 574, 946], [184, 589, 919], [200, 606, 887], [208, 618, 859], [213, 624, 840]],
 'kanzel_unterkante':[[213, 624, 840], [195, 655, 819], [154, 688, 790], [111, 719, 759], [103, 739, 739], [87, 754, 726], [46, 775, 715]],
 'kanzel_mittellinie':[[0, 638, 976], [0, 668, 939], [0, 695, 911], [0, 724, 873], [0, 747, 834], [0, 759, 810]],
 'lampenschacht_oben':[[0, 759, 810], [80, 730, 820]],
 'lampenschacht_seite':[[80, 730, 820], [82, 730, 810], [63, 751, 765], [46, 775, 716]],
 'kanzel_falz':[[161, 372, 1065], [150, 494, 1014], [130, 589, 956], [112, 636, 901], [86, 718, 833], [84, 729, 820]],
 'scheibe_seitenkante':[[129, 397, 1083], [116, 466, 1053], [93, 551, 1012], [71, 606, 983]],
 'scheibe_mitte':[[0, 464, 1150], [0, 494, 1122], [0, 530, 1087], [0, 562, 1057], [0, 584, 1033], [0, 609, 1008], [0, 638, 976]],
 'tfl_schlitz_unten':[[227, 624, 833], [212, 651, 810], [192, 669, 780], [183, 684, 766], [144, 709, 753], [104, 739, 738]],
 'innenblende':[[170, 574, 945], [183, 566, 933], [248, 577, 863], [243, 536, 824], [239, 501, 809], [305, 466, 790], [286, 511, 794], [268, 553, 805], [236, 588, 817], [225, 619, 833], [213, 624, 840], [200, 606, 887], [184, 589, 919], [170, 574, 945]],
 'innenblende_lufteinlass':[[85, 519, 865], [95, 565, 927], [95, 574, 899], [85, 539, 856], [85, 519, 865]],
 'oberteil_oben':[[225, 619, 833], [236, 588, 817], [232, 553, 804], [229, 512, 793], [225, 466, 788], [223, 435, 785], [218, 365, 783], [217, 353, 780]],
 'oberteil_unten':[[46, 775, 715], [85, 750, 715], [134, 706, 703], [158, 669, 688], [179, 637, 673]],
 'fuge_oberteil_flanke':[[217, 353, 780], [221, 358, 766], [227, 365, 749], [240, 376, 727], [240, 372, 718], [239, 354, 702], [237, 319, 679], [234, 284, 649], [228, 214, 614], [220, 133, 571], [220, 108, 564], [220, 59, 556], [220, 27, 550]],
 'flanke_vorderkante':[[179, 637, 673], [183, 600, 655], [189, 551, 624], [195, 502, 594], [195, 450, 538], [189, 410, 503], [186, 396, 489], [174, 378, 460], [162, 361, 431], [150, 352, 391], [132, 346, 351], [123, 344, 310], [96, 349, 259], [35, 354, 198]],
 'flanke_unterkante':[[35, 354, 198], [33, 336, 185], [81, 202, 186], [95, 164, 190], [104, 139, 203], [104, 125, 208], [107, 68, 217], [109, -4, 222], [126, -67, 226], [148, -148, 230]],
 'flanke_hinterkante':[[148, -148, 230], [147, -119, 253], [147, -96, 280], [152, -90, 315], [166, -64, 325], [180, -42, 336], [192, 10, 385], [193, 14, 394], [192, 10, 407], [191, -13, 445], [182, -26, 462], [172, -52, 467], [159, -83, 477], [139, -111, 504]],
 'flanke_oberkante':[[139, -111, 504], [144, -77, 530], [151, -23, 566], [158, 13, 578], [165, 49, 593], [171, 78, 609], [182, 131, 640], [191, 171, 675], [199, 202, 707]],
 'flanke_klinge':[[143, -55, 496], [180, 43, 562], [214, 129, 623], [231, 172, 656], [224, 207, 685], [220, 230, 705], [217, 234, 724]],
 'flanke_oeffnung':[[176, -8, 317], [177, -2, 326], [185, 43, 364], [191, 79, 391], [182, 107, 396], [174, 133, 400], [168, 156, 395], [152, 183, 369], [144, 199, 347], [141, 205, 337], [140, 199, 329], [137, 162, 306], [131, 129, 292], [127, 108, 288], [147, 59, 293], [168, 8, 300], [172, -4, 307], [176, -8, 317]],
 'flanke_falz_oben':[[190, -33, 482], [186, 43, 461], [181, 121, 431], [168, 170, 415], [163, 187, 405], [163, 216, 377], [163, 237, 352]],
 'fuge_flanke_bug':[[163, 237, 352], [152, 258, 337], [138, 290, 326], [117, 339, 309]],
 'flanke_falz_unten':[[186, -26, 463], [184, 43, 440], [181, 114, 413], [179, 149, 403]],
 'spitze_schwarz_hinten':[[139, -111, 504], [168, -68, 490], [190, -33, 482]],
 'weiss_oben':[[217, 234, 724], [234, 284, 723], [238, 389, 721], [209, 589, 715], [179, 637, 673]],
 'weiss_unten':[[224, 230, 709], [232, 284, 710], [219, 561, 701], [207, 589, 670], [218, 526, 619], [222, 498, 593]],
 'schwarz_unten':[[227, 170, 658], [222, 410, 650], [220, 512, 648], [217, 524, 636], [217, 489, 594]],
 'cyan_linie':[[230, 230, 705], [231, 261, 704], [237, 410, 700], [236, 438, 699]],
 'schrift_r125':[[232, 422, 681], [234, 438, 699], [219, 564, 691], [218, 556, 678], [232, 422, 681]],
 'tank_mittellinie':[[0, -215, 812], [0, -210, 825], [0, -188, 846], [0, -175, 866], [0, -164, 879], [0, -153, 891], [0, -133, 904], [0, -75, 935], [0, -39, 955], [0, -17, 966], [0, -1, 970], [0, 19, 971], [0, 48, 969], [0, 113, 961], [0, 160, 955], [0, 207, 946], [0, 228, 940], [0, 239, 931], [0, 264, 908], [0, 279, 886], [0, 288, 863], [0, 295, 846], [0, 308, 837]],
 'tank_falz':[[45, -83, 897], [103, -47, 904], [153, -15, 904], [156, 56, 889], [158, 144, 860], [153, 162, 856], [147, 187, 860], [140, 211, 871]],
 'tank_schulter':[[140, -38, 907], [108, -15, 933], [104, -4, 942], [99, 35, 942], [86, 124, 931], [90, 195, 928]],
 'tank_unterkante':[[99, -198, 735], [107, -161, 732], [130, -52, 729], [139, 55, 728], [145, 126, 720], [146, 137, 718]],
 'tank_vorn_unten':[[146, 137, 718], [153, 148, 736], [150, 197, 777], [139, 229, 793], [98, 277, 806]],
 'tank_mulde':[[152, 180, 851], [151, 183, 830], [149, 194, 809], [148, 211, 793], [136, 232, 798], [110, 278, 815]],
 'tank_hinten':[[99, -198, 735], [93, -177, 758], [88, -159, 777], [78, -164, 790], [48, -198, 813], [0, -215, 812]],
 'seitendeckel_oben':[[67, -549, 759], [78, -490, 752], [102, -368, 749], [101, -329, 742], [99, -198, 729], [117, -89, 728], [138, 37, 727], [148, 109, 722], [151, 130, 714], [151, 123, 699]],
 'seitendeckel_unten':[[151, 130, 714], [153, 123, 699], [156, 102, 674], [139, 26, 658], [137, 19, 652], [123, -67, 602], [107, -154, 533], [111, -167, 533], [117, -182, 530], [105, -240, 583], [92, -321, 623], [79, -442, 683], [71, -520, 733], [67, -549, 759]],
 'seitendeckel_dreieck':[[114, -371, 713], [107, -286, 647], [103, -214, 667], [110, -314, 703], [114, -371, 713]],
 'dreieck_vorn':[[166, 147, 722], [199, 202, 707], [178, 131, 640], [165, 77, 609], [142, -23, 570], [141, -6, 610], [139, 23, 656], [152, 102, 674], [159, 134, 701], [166, 147, 722]],
 'fahrersitz_oben':[[0, -558, 862], [0, -519, 869], [0, -470, 851], [0, -412, 833], [0, -354, 819], [0, -291, 814], [0, -242, 819], [0, -229, 821], [0, -218, 816]],
 'fahrersitz_unten':[[37, -210, 814], [62, -179, 789], [73, -169, 772], [85, -181, 754], [92, -204, 736], [94, -248, 736], [98, -330, 746], [90, -369, 753], [83, -403, 772], [65, -492, 810], [93, -522, 834], [118, -543, 860]],
 'soziussitz_oben':[[0, -830, 973], [0, -823, 981], [0, -752, 972], [0, -655, 957], [0, -640, 961], [0, -625, 956], [0, -599, 953], [0, -577, 939], [0, -553, 913], [0, -544, 898], [0, -548, 867]],
 'soziussitz_unten':[[39, -824, 973], [63, -743, 956], [88, -657, 939], [99, -627, 932], [65, -588, 898], [66, -549, 862]],
 'heck_blau':[[62, -848, 957], [88, -739, 945], [113, -634, 930], [190, -581, 899], [165, -537, 854], [141, -492, 813], [116, -433, 782], [92, -376, 752], [95, -450, 755], [97, -512, 762], [112, -549, 784], [124, -604, 825], [139, -665, 875], [142, -712, 910], [98, -786, 939], [62, -848, 957]],
 'heck_falz':[[92, -787, 938], [152, -710, 912], [169, -651, 903], [190, -581, 899]],
 'heck_schwarz_unten':[[0, -920, 979], [21, -918, 967], [18, -827, 915], [30, -801, 869], [26, -792, 859], [34, -767, 850], [58, -681, 822], [64, -646, 800], [75, -577, 764], [67, -549, 759]],
 'heck_deckel_mitte':[[0, -920, 979], [0, -898, 978], [0, -830, 975]],
 'ruecklicht_umriss':[[21, -917, 965], [30, -879, 939], [43, -840, 916], [42, -829, 898], [29, -809, 867], [0, -812, 866], [0, -825, 871], [0, -840, 895], [0, -917, 966]],
 'halter_arm_oben':[[0, -772, 849], [0, -794, 846], [0, -926, 815], [0, -975, 817], [0, -1004, 812], [0, -1011, 803]],
 'halter_arm_unten':[[0, -1011, 803], [0, -1004, 794], [0, -972, 791], [0, -904, 784], [0, -884, 790], [0, -704, 811], [0, -679, 807], [0, -650, 798]],
 'halter_platte':[[73, -880, 784], [73, -912, 751], [71, -930, 727], [42, -951, 700], [31, -965, 690], [18, -1027, 607], [-18, -1027, 607]],
 'schwinge_l_umriss':[[-127, -218, 438], [-127, -378, 474], [-127, -433, 448], [-127, -480, 421], [-127, -576, 376], [-127, -663, 344], [-127, -706, 337], [-127, -725, 318], [-127, -725, 299], [-127, -711, 284], [-127, -625, 290], [-127, -529, 304], [-127, -409, 326], [-127, -318, 338], [-127, -218, 345]],
 'schwinge_l_fenster':[[-127, -404, 438], [-127, -466, 405], [-127, -481, 390], [-127, -483, 374], [-127, -469, 366], [-127, -409, 376], [-127, -308, 381], [-127, -361, 419]],
 'rahmenplatte_l_hinten':[[-138, -63, 592], [-141, -167, 520], [-141, -215, 428], [-141, -213, 406], [-138, -188, 342], [-136, -178, 310], [-134, -157, 260], [-134, -149, 244]],
 'rahmenplatte_l_vorn':[[-138, -21, 581], [-140, -92, 485], [-140, -113, 460], [-140, -120, 435], [-139, -117, 392], [-139, -106, 364], [-138, -113, 342], [-134, -108, 249], [-134, -149, 244]],
 'motordeckel_l':[[-112, -108, 451], [-112, -47, 434], [-112, -18, 391], [-112, -33, 348], [-112, -90, 308], [-112, -104, 269]],
 'fersenblech_l':[[-150, -230, 400], [-150, -334, 474], [-150, -375, 485], [-150, -356, 416], [-150, -302, 383], [-150, -302, 385], [-150, -300, 350]],
 'fersenblech_r':[[142, -373, 482], [142, -337, 473], [140, -218, 388], [138, -209, 342], [138, -231, 349], [150, -283, 351], [150, -315, 385], [150, -340, 417], [142, -373, 482]],
 'kette_oben_aussen':[[-68, -219, 403], [-68, -357, 406], [-68, -444, 408], [-68, -535, 414], [-68, -632, 409], [-68, -675, 416]],
 'kette_unten_aussen':[[-68, -319, 276], [-68, -439, 249], [-68, -536, 227], [-68, -603, 213], [-68, -676, 203]],
 'kettenschutz':[[-90, -458, 442], [-90, -458, 448], [-90, -781, 446], [-90, -725, 433], [-90, -590, 417], [-90, -562, 421]],
 'staender_rohr':[[-140, -112, 211], [-140, -238, 218], [-140, -306, 220]],
 'staender_fuss':[[-155, -316, 250], [-155, -324, 236], [-155, -316, 216], [-155, -301, 211]],
 'gabel_mitte':[[95, 518, 594], [95, 568, 491], [95, 616, 379], [95, 661, 294]],
 'schutzblech_oben':[[0, 822, 569], [0, 757, 602], [0, 696, 618], [0, 624, 615], [0, 545, 595], [0, 470, 547], [0, 405, 479], [0, 364, 405]],
 'schutzblech_seite_unten':[[0, 822, 568], [60, 776, 568], [105, 684, 562], [112, 668, 542], [112, 667, 526], [120, 683, 468], [126, 697, 419], [130, 695, 394], [132, 685, 348], [125, 637, 419], [112, 608, 478]],
 'topf_silber_kappe':[[259, -736, 489], [235, -694, 492], [275, -667, 462], [262, -695, 380], [240, -729, 390], [225, -747, 424], [259, -736, 489]],
 'topf_haube_oben':[[249, -682, 505], [247, -663, 507], [222, -550, 465], [216, -479, 431], [219, -443, 410]],
 'topf_kante_seite':[[284, -665, 463], [280, -638, 410], [276, -599, 396], [270, -544, 393], [250, -412, 343], [235, -371, 323]],
 'topf_unten':[[255, -702, 381], [250, -624, 348], [235, -513, 305], [219, -451, 277], [170, -342, 236], [130, -275, 208], [110, -230, 192], [90, -163, 191]],
 'topf_schild_vorn':[[215, -430, 403], [205, -378, 370], [192, -329, 327], [180, -291, 298], [140, -202, 249], [134, -188, 223], [134, -195, 213], [160, -250, 229], [190, -322, 267], [225, -372, 321], [215, -430, 403]],
 'kat_kasten_unten':[[60, -167, 204], [60, -162, 181], [60, 100, 178], [60, 136, 200]],
 'spiegel_r_umriss':[[256, 604, 1102], [310, 634, 1099], [372, 664, 1090], [366, 660, 1040], [320, 640, 1022], [234, 596, 1022], [234, 589, 1045], [256, 604, 1102]],
 'spiegel_r_stiel':[[236, 654, 1024], [180, 655, 1000], [105, 657, 977], [97, 650, 955]],
 'spiegel_r_fuss':[[90, 605, 980], [88, 636, 979], [70, 672, 975], [76, 668, 946], [88, 660, 929], [98, 644, 938], [108, 605, 972]],
 'scheibe_fuss':[[127, 423, 1071], [107, 505, 1034], [87, 565, 1003], [75, 605, 983], [0, 638, 975]],
 'griff_r':[[347, 310, 873], [349, 306, 879], [250, 368, 901]],
}
# --- Farben: Name in der Palette -> ((linear r,g,b,a), metallic, rauheit); HEX = Anzeige
HEX=dict(lack='#1D30C2',weiss='#F1F1F1',feld='#0B0B0D',cyan='#3CC8E9',gold='#C98C23',felge='#1B2F9E',plastik='#1E1E1F',kasten='#191919',sitz='#262627',gefraest='#B9BABB',topf='#1A1A1C',haube='#5A5B5D',kappe='#B4B5B6',kette='#4B4A48',ruecklicht='#B0141A',reflektor='#C9661E',gummi='#1B1B1C',kotfluegel='#0A0A0B',stahl='#8A8C90')
def linear(h,a=1.):
    c=[int(h[i:i+2],16)/255 for i in(1,3,5)];return tuple(round(q/12.92 if q<=.04045 else((q+.055)/1.055)**2.4,4) for q in c)+(a,)
GLANZ=dict(lack=(.35,.22),weiss=(0,.3),feld=(0,.32),cyan=(0,.32),gold=(1,.32),felge=(.25,.38),plastik=(0,.58),kasten=(0,.5),sitz=(0,.82),gefraest=(1,.34),topf=(.3,.5),haube=(.2,.5),kappe=(1,.36),kette=(.9,.4),ruecklicht=(0,.12),reflektor=(0,.15),gummi=(0,.85),kotfluegel=(0,.2),stahl=(1,.3))
FARBEN={k:(linear(HEX[k]),*GLANZ[k]) for k in HEX}
# --- Helfer
def linie(n,s=1):
    """Linie als (N,3); s=-1 spiegelt nach links"""
    return np.array(LINIEN[n],float)*[s,1,1]
def punkt(n,s=1):return np.array(PUNKTE[n],float)*[s,1,1]
def halbe_breite(z):return np.interp(z,FLANKE_BREITE[::-1,0],FLANKE_BREITE[::-1,1])
def um_lenkachse(V,grad):
    """Punkte um die Lenkachse drehen (+ = Rad nach links), zum Pruefen auf Beruehrung"""
    A=np.array([0,757.5,0.]);k=np.array([0,-math.sin(math.radians(LENKWINKEL)),math.cos(math.radians(LENKWINKEL))]);V=np.asarray(V,float)-A;c,s=math.cos(math.radians(grad)),math.sin(math.radians(grad))
    return A+V*c+np.cross(k,V)*s+np.outer(V@k,k)*(1-c)
def eingefedert(V,mm):
    """Teile an fork_lower/wheel_f entlang der Gabel nach oben schieben"""
    w=math.radians(LENKWINKEL);return np.asarray(V,float)+np.array([0,-math.sin(w),math.cos(w)])*mm
# --- Dekorbogen tex/dekor_r125.png: V = Punkte (N,3) in Baulage -> Bildlage 0..1, jede Seite fuer sich, Schrift bleibt ueberall lesbar
BW,BH,PX=4096,2048,4.6
def _uv(u,v):return np.stack([np.asarray(u)/BW,np.asarray(v)/BH],1)
def uv_flanke(V,N=None):                    # Seite y 700..150, z 760..560: rechts Zeile 1, links Zeile 2
    x,y,z=np.asarray(V,float).T;l=x<0;return _uv(np.where(l,20+(700-y)*PX,20+(y-150)*PX),np.where(l,980,20)+np.clip(760-z,0,205)*PX)
def uv_kotfluegel(V,N=None):                # von vorn/oben: x -70..70, Bogenlaenge ueber z 620..540
    x,y,z=np.asarray(V,float).T;return _uv(2700+(70-x)*PX,20+(620-z)*PX)
def uv_kanzel_l(V,N=None):                  # nur linke Nasenseite: Streifenzeichen, x -90..-215, z 900..790
    x,y,z=np.asarray(V,float).T;return _uv(2700+np.clip(-x-90,0,125)*PX,980+np.clip(900-z,0,110)*PX)
if __name__=='__main__':
    ok=all(len(v)>1 for v in LINIEN.values());print('Linien',len(LINIEN),'Punkte',len(PUNKTE),'ok' if ok else 'FEHLER')
    r=um_lenkachse([[54,AF[1]-RF,AF[2]],[-54,AF[1]-RF,AF[2]]],30);print('Reifen hinten bei 30 Grad',r.round());print('Lenkerende bei 30 Grad',um_lenkachse([PUNKTE['griff_ende'],np.array(PUNKTE['griff_ende'])*[-1,1,1]],30).round())
    print('Nachlauf',757.5-AF[1],'Spur Rohr/Achse',round((gabel_y(295)-achse_y(295))*math.cos(math.radians(LENKWINKEL)),1))
