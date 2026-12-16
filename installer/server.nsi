; Devis23 — installateur du SERVEUR (PostgreSQL 18 + base + serveur + interface). makensis -DVERSION=x.y.z -DBUNDLE=dossier server.nsi
Unicode true
ManifestDPIAware true
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "WinVer.nsh"
!include "x64.nsh"
!include "FileFunc.nsh"
Var NOPS

Name "Devis23 — Serveur"
OutFile "${OUTDIR}/Devis23-Server-Setup-${VERSION}.exe"
InstallDir "$PROGRAMFILES64\Devis23"
RequestExecutionLevel admin
SetCompressor /SOLID lzma
BrandingText "Devis23 ${VERSION}"
VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "Devis23 Server"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "FileDescription" "Devis23 - installateur du serveur"
VIAddVersionKey "LegalCopyright" "ETP"
!define MUI_ICON "${BUNDLE}/../icon.ico"
!define MUI_UNICON "${BUNDLE}/../icon.ico"
!define MUI_WELCOMEPAGE_TITLE "Devis23 — السيرفر"
!define MUI_WELCOMEPAGE_TEXT "سيُثبّت هذا البرنامج على هذا الحاسوب:$\r$\n• قاعدة البيانات PostgreSQL 18$\r$\n• سيرفر Devis23 (يعمل تلقائياً مع Windows)$\r$\n• النسخ الاحتياطي التلقائي المشفّر$\r$\n$\r$\nالبيانات تُحفظ في C:\Devis23 ولا تُحذف عند التحديث.$\r$\n$\r$\nInstallation du serveur Devis23 (PostgreSQL 18 inclus). Les données (C:\Devis23) sont conservées lors des mises à jour."
!define MUI_FINISHPAGE_RUN
!define MUI_FINISHPAGE_RUN_FUNCTION LaunchApp
!define MUI_FINISHPAGE_RUN_TEXT "فتح Devis23"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "Arabic"
!insertmacro MUI_LANGUAGE "French"

Function LaunchApp
  Exec '"$WINDIR\System32\wscript.exe" "$INSTDIR\launcher\Devis23.vbs"'
FunctionEnd

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_OK|MB_ICONSTOP "Devis23 Server : Windows 64 bits requis." /SD IDOK
    Abort
  ${EndIf}
  ${IfNot} ${AtLeastWin10}
    MessageBox MB_OK|MB_ICONSTOP "سيرفر Devis23 يتطلّب Windows 10 أو 11.$\r$\nLe serveur Devis23 nécessite Windows 10 ou 11." /SD IDOK
    Abort
  ${EndIf}
  SetRegView 64
  ; /NOPS : mise à jour depuis l'application — run-update.ps1 lance lui-même l'arrêt et la configuration
  StrCpy $NOPS 0
  ${GetParameters} $R0
  ClearErrors
  ${GetOptions} $R0 "/NOPS" $R1
  ${IfNot} ${Errors}
    StrCpy $NOPS 1
  ${EndIf}
FunctionEnd

Section "Devis23"
  SetShellVarContext all
  ; mise à jour : arrêt des services de la version précédente (données conservées)
  ${If} $NOPS == 0
  ${AndIf} ${FileExists} "$INSTDIR\setup\uninstall-server.ps1"
    DetailPrint "Arrêt de la version précédente…"
    nsExec::ExecToLog 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$INSTDIR\setup\uninstall-server.ps1" -Root "$INSTDIR"'
  ${EndIf}
  RMDir /r "$INSTDIR\server"
  RMDir /r "$INSTDIR\client"
  RMDir /r "$INSTDIR\database"
  RMDir /r "$INSTDIR\chrome"
  SetOutPath "$INSTDIR"
  File /r "${BUNDLE}/*.*"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  DetailPrint "Devis23 : PostgreSQL, base de données et service (1 à 3 minutes)…"
  ${If} $NOPS == 0
    nsExec::ExecToLog 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$INSTDIR\setup\setup-server.ps1" -Root "$INSTDIR"'
    Pop $0
  ${Else}
    StrCpy $0 0
  ${EndIf}
  ${If} $0 != 0
    MessageBox MB_OK|MB_ICONEXCLAMATION "فشل إعداد سيرفر Devis23 (الرمز $0). السجل في C:\Devis23\logs$\r$\nLa configuration du serveur a échoué. Journal : C:\Devis23\logs" /SD IDOK
    SetErrorLevel 2
  ${EndIf}
  CreateDirectory "$APPDATA\Devis23"
  FileOpen $1 "$APPDATA\Devis23\client.ini" w
  FileWrite $1 "server=http://127.0.0.1:4710$\r$\n"
  FileClose $1
  CreateShortcut "$DESKTOP\Devis23.lnk" "$WINDIR\System32\wscript.exe" '"$INSTDIR\launcher\Devis23.vbs"' "$INSTDIR\icon.ico"
  CreateDirectory "$SMPROGRAMS\Devis23"
  CreateShortcut "$SMPROGRAMS\Devis23\Devis23.lnk" "$WINDIR\System32\wscript.exe" '"$INSTDIR\launcher\Devis23.vbs"' "$INSTDIR\icon.ico"
  CreateShortcut "$SMPROGRAMS\Devis23\Données et journaux (C:\Devis23).lnk" "C:\Devis23"
  WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\Devis23" "DisplayName" "Devis23 Server"
  WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\Devis23" "DisplayVersion" "${VERSION}"
  WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\Devis23" "Publisher" "ETP"
  WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\Devis23" "DisplayIcon" "$INSTDIR\icon.ico"
  WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\Devis23" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  ${If} $0 == 0
    MessageBox MB_OK|MB_ICONINFORMATION "تمّ تثبيت Devis23 وتشغيله.$\r$\nالدخول الأول: admin / Admin@2026$\r$\nعنوان السيرفر لحواسيب الموظفين: C:\Devis23\LISEZ-MOI.txt" /SD IDOK
  ${EndIf}
SectionEnd

Section "Uninstall"
  SetShellVarContext all
  nsExec::ExecToLog 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$INSTDIR\setup\uninstall-server.ps1" -Root "$INSTDIR"'
  Delete "$DESKTOP\Devis23.lnk"
  RMDir /r "$SMPROGRAMS\Devis23"
  RMDir /r "$INSTDIR"
  DeleteRegKey HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\Devis23"
  MessageBox MB_OK "البيانات والنسخ الاحتياطية بقيت في C:\Devis23.$\r$\nLes données et sauvegardes restent dans C:\Devis23." /SD IDOK
SectionEnd
