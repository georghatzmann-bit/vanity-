#!/bin/bash
# Uebersetzt kunst/buehne.fx nach assets/buehne.ps. Braucht wine und einen Uebersetzer fxc.exe (D3DCompiler), Pfad in FXC
set -e; cd "$(dirname "$0")"; : "${FXC:?FXC=Pfad zu fxc.exe setzen}"; WINEDEBUG=-all wine "$FXC" buehne.fx ../assets/buehne.ps ps_2_0
