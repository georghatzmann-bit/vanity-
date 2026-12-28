"""Fantic Motor Caballero 125 Motard: gemeinsame Masse beider Bauer (Beschreibung: uebergabe/fantic_soll.md).
mm, x rechts, y vorn, z oben, Nullpunkt am Boden mitten zwischen den Raedern. BAULAGE = ausgefedert (susp = 0), genau so gehoert das GLB gebaut.
Alle Punkte = rechte Seite (x > 0) oder Mitte, links gespiegelt, wenn nicht anders gesagt."""
import numpy as np
# --- Raeder
AF=(0,697.5,294.5);AR=(0,-697.5,307.5)      # Achsmitten
RF,RR=294.5,307.5;BF,BR=100,130             # Reifen: Aussenradius, Breite
FELGE_INNEN,FELGE_HORN=200,232              # Radien, vom Foto
# --- Lenkung: Achse durch LK_OBEN und LK_UNTEN
LENKWINKEL=22.6                             # Grad aus der Senkrechten, ausgefedert (in Fahrt 24,1)
GABEL_X=97                                  # Standrohrmitte neben der Mitte; 26 vor der Lenkachse, Radachse 38 vor der Rohrmitte
def gabel_y(z):return 656.3-0.4163*(z-295)     # y der Standrohrmitte in Hoehe z
ROT_UNTEN_Z=604                             # hier endet das rote Aussenrohr, darunter Chrom
# --- Schwinge, Federbein unten, Kettenrad (haengen am Rad, nicht am Rahmen)
SCHWINGE=(0,-171,454);FB_UNTEN=(25,-216,512);KETTENRAD=(-60,-698,307)
# --- Punkte an Rahmen und Lenker
LK_OBEN=(0, 330, 1011)
LK_UNTEN=(0, 384, 882)
KAPPE=(97, 327, 1089)
BR_OBEN=(0, 342, 1072)
BR_UNTEN=(0, 438, 855)
FB_OBEN=(25, -145, 706)
MOTOR_VORN=(70, 203, 535)
MOTOR_VORN2=(70, 182, 483)
MOTOR_UNTEN=(70, 123, 494)
KURBEL=(0, 37, 435)
KUPPLUNG=(132, -49, 456)
KICKWELLE=(140, -120, 501)
KICK_OBEN=(145, -94, 638)
AUSLASS=(0, 140, 488)
KOPF_OBEN=(0, 95, 556)
RITZEL=(-60, -109, 455)
TANK_HINTEN=(0, 43, 882)
TANK_VORN=(0, 238, 955)
SITZ_VORN=(0, 165, 1004)
SITZ_HINTEN=(0, -588, 955)
HECK_SCHRAUBE_R=(77, -131, 772)
HECK_SCHRAUBE_D=(98, -207, 772)
HECKRAHMEN_ENDE=(0, -643, 894)
STREBE_UNTEN=(130, -239, 511)
STREBE_OBEN=(130, -440, 722)
SPOILER_OBEN=(192, 286, 855)
SPOILER_UNTEN=(206, 266, 741)
KUEHLER_MITTE=(120, 250, 663)
TOPF_VORN=(130, -443, 650)
TOPF_HINTEN=(130, -694, 799)
RASTE=(200, -143, 392)
PEDAL=(157, -53, 385)
STAENDER=(-130, -262, 341)
STAENDER_FUSS=(-130, -469, 587)
IK_SEAT=(0, -132, 910)
IK_HAND=(332, 232, 1169)
IK_FOOT=(190, -143, 397)
IK_PASS_SEAT=(0, -431, 952)
IK_PASS_FOOT=(150, -410, 598)
LICHT_VORN=(0, 497, 940)
LICHT_HINTEN=(0, -951, 956)
KENNZEICHEN=(0, -1096, 771)
TASCHE=(0, -721, 1008)
GRIFF_AUSSEN=(391, 221, 1171)
GRIFF_INNEN=(265, 240, 1165)
HAND_OBEN=(468, 355, 1179)
HAND_INNEN=(257, 333, 1117)
HAND_UNTEN=(397, 322, 1074)
SPIEGEL=(375, 178, 1081)
MASKE_SPITZE=(93, 409, 1153)
MASKE_BREIT=(154, 442, 1031)
MASKE_KINN=(33, 540, 887)
LAMPE_OBEN=(65, 486, 972)
LAMPE_UNTEN=(46, 479, 908)
BLINKER_VORN=(149, 439, 972)
BLINKER_HINTEN=(130, -1052, 921)
TANKDECKEL=(0, 207, 1034)
HECKSPITZE=(0, -1029, 962)
HALTER_UNTEN=(0, -1018, 751)
HALTER_SPITZE=(0, -1173, 792)
HAUPTZYL_H=(135, -164, 543)
KUEHLER_AUSLAUF=(155, 236, 636)
SCHELLE_UNTEN=(59, 184, 594)
DECKELSCHRAUBE=(173, -40, 452)
# --- Auspuff rechts: x,y,z,Radius; Rohrmitte vom Auslass bis zum Topf (hinter Punkt 18 geschaetzt)
AUSPUFF=[(0, 140, 488, 14),
 (-2, 229, 473, 14),
 (4, 260, 456, 15),
 (28, 242, 411, 19),
 (58, 209, 375, 24),
 (86, 186, 390, 29),
 (110, 167, 422, 35),
 (126, 153, 455, 40),
 (137, 144, 486, 44),
 (144, 139, 511, 47),
 (149, 135, 537, 48),
 (151, 129, 569, 48),
 (152, 120, 600, 47),
 (149, 102, 621, 44),
 (142, 77, 635, 40),
 (127, 51, 642, 34),
 (108, 15, 642, 26),
 (89, -41, 625, 18),
 (80, -96, 610, 14),
 (74, -230, 611, 14),
 (100, -359, 629, 14),
 (130, -443, 650, 16)]
# --- Umrisse, auf beiden Fotos geprueft (+-10)
UMRISS={
 'spoiler_aussen':[[222, 415, 812], [216, 403, 825], [204, 377, 849], [186, 337, 877], [146, 285, 919], [95, 232, 958], [61, 195, 981], [57, 173, 983], [69, 152, 975], [76, 148, 969], [111, 181, 930], [134, 202, 906], [159, 221, 877], [166, 223, 866], [167, 217, 860], [163, 207, 860], [124, 120, 872], [95, 45, 883], [96, 39, 877], [103, 8, 842], [116, -38, 796], [122, -3, 793], [158, 141, 789], [186, 211, 783], [192, 227, 774], [194, 230, 763], [195, 225, 736], [195, 214, 708], [198, 204, 680], [201, 207, 669], [204, 216, 666], [206, 227, 668], [213, 265, 690], [225, 335, 738], [225, 389, 777], [225, 411, 801]],
 'spoiler_loecher_mitte':[[118, 85, 846], [152, 155, 832], [182, 221, 825]],
 'spoiler_schrauben':[[192, 286, 855], [206, 266, 741]],
 'sitz_oberkante_mitte_x0':[[0, 165, 1004], [0, 155, 1017], [0, 138, 1013], [0, 67, 978], [0, 9, 950], [0, -48, 927], [0, -82, 917], [0, -128, 913], [0, -174, 916], [0, -248, 923], [0, -334, 936], [0, -403, 950], [0, -521, 962], [0, -571, 965], [0, -588, 955]],
 'sitz_naht_seite':[[85, 39, 876], [85, -8, 888], [85, -104, 894], [85, -160, 898], [85, -245, 906], [85, -329, 913], [85, -396, 921], [85, -505, 933]],
 'sitz_unterkante':[[110, 39, 878], [110, 8, 843], [110, -38, 795], [110, -51, 787], [110, -104, 785], [110, -138, 795], [110, -280, 826], [110, -395, 879], [110, -483, 922], [110, -549, 952]],
 'heck_aussen':[[91, -145, 795], [94, -165, 772], [98, -188, 751], [101, -218, 741], [113, -409, 721], [117, -475, 728], [119, -504, 754], [110, -577, 826], [102, -643, 885], [100, -659, 892], [97, -682, 928], [96, -689, 936], [88, -776, 944], [83, -843, 952], [76, -920, 966], [75, -940, 974], [75, -943, 982], [75, -926, 990], [88, -775, 979], [108, -595, 968], [113, -548, 952], [118, -482, 922], [112, -395, 879], [105, -280, 826]],
 'heck_loch':[[119, -503, 871]],
 'heck_naht_heckteil':[[105, -549, 950], [105, -655, 892]],
 'dreieckplatte':[[118, -217, 743], [118, -244, 675], [118, -274, 598], [118, -284, 590], [118, -297, 593], [118, -314, 615], [118, -409, 720]],
 'dreieck_praegungen':[[118, -278, 709], [118, -319, 697], [118, -360, 688], [118, -288, 661], [118, -324, 652], [118, -297, 621]],
 'strebe':[[130, -239, 511], [130, -440, 722]],
 'holm_unterkante':[[95, 222, 771], [95, 160, 736], [95, 65, 736], [95, -9, 736], [95, -37, 723], [95, -71, 698], [95, -110, 672], [95, -138, 636], [95, -155, 601], [95, -167, 567], [95, -161, 536], [95, -156, 504]],
 'holm_hinterkante':[[95, -124, 791], [95, -121, 755], [95, -124, 732], [95, -141, 687], [95, -155, 647], [95, -172, 601], [95, -190, 564], [95, -204, 562], [95, -218, 522], [95, -231, 482], [95, -225, 424], [95, -213, 378], [95, -199, 332]],
 'unterzug_mitte':[[62, 231, 637], [62, 212, 580], [62, 183, 511], [62, 146, 430], [62, 112, 384], [62, 72, 343], [62, 15, 320], [62, -48, 307], [62, -106, 304], [62, -146, 310], [62, -174, 323]],
 'tank':[[0, 281, 1010], [0, 267, 992], [0, 238, 955], [60, 265, 1018], [60, 240, 1017], [60, 167, 1016], [60, 144, 992], [60, 43, 882]],
 'tankdeckel':[[0, 245, 1016], [0, 241, 1035], [0, 207, 1041], [0, 178, 1035], [0, 169, 1015]],
 'kuehler':[[120, 310, 706], [120, 305, 644], [120, 277, 641], [120, 261, 624], [120, 221, 619], [120, 193, 644], [120, 189, 661]],
 'schwinge_oben':[[100, -233, 475], [100, -283, 458], [100, -343, 445], [100, -517, 404], [100, -624, 371], [100, -671, 350], [100, -735, 320]],
 'schwinge_unten':[[100, -250, 404], [100, -343, 371], [100, -437, 337], [100, -551, 310], [100, -632, 289], [100, -672, 283], [100, -732, 276]],
 'maske_seite':[[0, 425, 1171], [0, 442, 1160], [0, 477, 1100], [0, 506, 1038], [0, 518, 998], [0, 520, 969], [0, 513, 929], [0, 505, 901], [0, 491, 898], [0, 482, 929]],
 'maske_hinterkante':[[100, 415, 1171], [100, 418, 1129], [100, 427, 1085], [100, 436, 1035], [100, 441, 1024]],
 'kotfluegel_oben':[[0, 821, 775], [0, 767, 814], [0, 709, 852], [0, 651, 875], [0, 594, 882], [0, 537, 880], [0, 480, 872]],
 'kotfluegel_unten':[[65, 790, 788], [65, 733, 816], [65, 699, 830], [65, 642, 837], [65, 586, 835], [65, 529, 825], [65, 473, 815]],
 'gabel_rot_unten':[[97, 547, 635], [97, 546, 607], [97, 505, 587], [97, 496, 618]],
 'motorhalter_vorn':[[70, 203, 535], [70, 182, 483], [70, 123, 494]],
 'rasten_halter':[[110, -174, 341], [110, -196, 358]],
 'daempfer_oben_unten':[[25, -145, 706], [25, -235, 512]],
 'seitenstaender':[[130, -262, 341], [130, -469, 587]],
}
# --- Dekorlage aus Foto 1 (+-10)
DEKOR={
 'spoiler_blau_oben (Rand oben hinten -> vorn)':[[102, 52, 869], [149, 165, 854], [194, 266, 837], [218, 372, 812], [222, 403, 809]],
 'spoiler_rot/blau Grenze hinten -> vorn':[[120, -8, 795], [115, 51, 829], [139, 125, 830], [169, 190, 826]],
 'spoiler_rot Unterkante':[[122, -18, 788], [142, 99, 792], [174, 187, 800], [204, 277, 803]],
 'FANTIC Spoiler (Anfang unten, Anfang oben, Ende unten, Ende oben)':[[191, 238, 813], [189, 247, 834], [225, 384, 790], [219, 396, 814]],
 'motor Spoiler (Anfang, Ende)':[[213, 315, 797], [225, 385, 788]],
 'roter Balken (4 Ecken)':[[209, 272, 731], [219, 331, 782], [225, 378, 777], [223, 325, 745]],
 'blauer Balken (Spitze unten, oben hinten, oben vorn, unten vorn)':[[202, 219, 679], [207, 255, 709], [219, 311, 745], [225, 357, 759]],
 'Rippe 1 unten':[[207, 255, 708], [217, 284, 704]],
 'Rippe 2':[[214, 291, 739], [225, 327, 732]],
 'Rippe 3':[[219, 323, 773], [225, 366, 761]],
 'caballero klein (unten, oben)':[[200, 217, 683], [203, 261, 761]],
 'heck_rot (Ecken)':[[103, -634, 907], [109, -580, 918], [118, -490, 875], [112, -382, 827], [107, -315, 771], [114, -428, 769], [118, -512, 777], [112, -556, 810]],
 'heck_blau Rand aussen':[[101, -653, 901], [106, -611, 838], [113, -552, 783], [118, -508, 760], [116, -456, 760], [106, -302, 765], [98, -188, 774], [95, -171, 782]],
 'heck Streifen weiss 1 (oben, unten)':[[111, -569, 922], [103, -246, 768]],
 'heck Streifen weiss 2':[[115, -534, 926], [96, -173, 793]],
 'heck Schraube':[[100, -204, 772]],
 'heckteil rot (vorn, hinten)':[[114, -545, 932], [92, -738, 962]],
 'FANTIC Schwinge (Anf unten, Anf oben, Ende unten, Ende oben)':[[100, -669, 297], [100, -662, 329], [100, -411, 372], [100, -412, 392]],
 'blaues Feld Schwinge (hinten, vorn oben, vorn unten)':[[100, -415, 391], [100, -347, 413], [100, -338, 392]],
 'FANTIC Rohr (oben, unten)':[[118, 437, 767], [118, 501, 646]],
 'FANTIC Schuetzer (oben, unten)':[[112, 570, 551], [112, 673, 395]],
 'Schuetzer rot (Spitze oben, unten)':[[120, 554, 474], [120, 635, 339]],
 'Schuetzer Ring':[[112, 664, 350]],
}
# --- Dekorbogen tex/dekor_fantic.png: Lage der Felder. V = Punkte (N,3) in Baulage, Ergebnis = Bildlage 0..1. Beide Seiten einzeln, damit Schrift ueberall lesbar bleibt
BW,BH,PX=4096,3072,2.7
def _uv(u,v):return np.stack([u/BW,v/BH],1)
def uv_seite(V,N=None):                     # Spoiler, Seitenteil, Heck: rechts Zeile 1, links Zeile 2; y 460..-1040, z 1020..660
    x,y,z=V.T;l=x<0;return _uv(np.where(l,20+(460-y)*PX,20+(y+1040)*PX),np.where(l,1000,20)+(1020-z)*PX)
def uv_maske(V,N=None):                     # von vorn: x 160..-160, z 1190..890
    x,y,z=V.T;return _uv(20+(160-x)*PX,1990+(1190-z)*PX)
_D=np.array([0,-abs(gabel_y(0)-gabel_y(1000))/1000,1.]);_D/=np.linalg.norm(_D);_Q=np.array([0,_D[2],-_D[1]])
def _rohr(V,z0,R):
    P=V-np.stack([np.sign(V[:,0])*GABEL_X,np.full(len(V),gabel_y(z0)),np.full(len(V),float(z0))],1);return -P@_D,R*np.arctan2(P@_Q,P[:,0]*np.sign(V[:,0]))
def uv_schuetzer(V,N=None):                 # laengs ab z 670 nach unten 380, quer -5..115 (0 = ganz aussen, 71 = ganz vorn)
    s,w=_rohr(V,670,45.);w=np.clip(w,-4,114);l=V[:,0]<0;return _uv(np.where(l,1230+(115-w)*PX,900+(w+5)*PX),1990+np.clip(s,2,375)*PX)
def uv_rohr(V,N=None):                      # rotes Rohr: laengs ab z 900 nach unten 280, quer +-35
    s,w=_rohr(V,900,28.);l=V[:,0]<0;return _uv(np.where(l,1780+(35-w)*PX,1570+(w+35)*PX),1990+s*PX)
def uv_hand(V,N=None):                      # Handschuetzer von vorn: |x| 240..480, z 1200..1070
    x,y,z=V.T;l=x<0;return _uv(np.where(l,2660+(-x-240)*PX,1990+(480-x)*PX),1990+(1200-z)*PX)
def uv_schwinge(V,N=None):                  # y -330..-690, z 430..290
    x,y,z=V.T;l=x<0;return _uv(np.where(l,2990+(-330-y)*PX,1990+(y+690)*PX),2370+(430-z)*PX)
