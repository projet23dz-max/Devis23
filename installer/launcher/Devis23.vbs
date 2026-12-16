' Devis23 - lanceur sans fenetre noire : execute Devis23.ps1 (PowerShell masque)
Set sh = CreateObject("WScript.Shell")
dir = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & dir & "\Devis23.ps1""", 0, False
