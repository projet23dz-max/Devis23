; Devis23 — installateur des POSTES (employés). Léger : l'interface vient du serveur. makensis -DVERSION=x.y.z -DLAUNCHER=dossier client.nsi
Unicode true
ManifestDPIAware true
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "nsDialogs.nsh"

Name "Devis23"
OutFile "${OUTDIR}/Devis23-Setup-${VERSION}.exe"
InstallDir "$LOCALAPPDATA\Programs\Devis23"
RequestExecutionLevel user
SetCompressor /SOLID lzma
BrandingText "Devis23 ${VERSION}"
VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "Devis23"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "FileDescription" "Devis23 - poste"
VIAddVersionKey "LegalCopyright" "ETP"
!define MUI_ICON "${LAUNCHER}/../icon.ico"
!define MUI_UNICON "${LAUNCHER}/../icon.ico"
!define MUI_FINISHPAGE_RUN
!define MUI_FINISHPAGE_RUN_FUNCTION LaunchApp
!define MUI_FINISHPAGE_RUN_TEXT "فتح Devis23"

Var ServerBox
Var ServerAddr

!insertmacro MUI_PAGE_WELCOME
Page custom ServerPage ServerLeave
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "Arabic"
!insertmacro MUI_LANGUAGE "French"

Function LaunchApp
  Exec '"$WINDIR\System32\wscript.exe" "$INSTDIR\Devis23.vbs"'
FunctionEnd

Function .onInit
  ; adresse déjà enregistrée (mise à jour) : gardée
  ClearErrors
  FileOpen $0 "$LOCALAPPDATA\Devis23\client.ini" r
  IfErrors done
  FileRead $0 $1
  FileClose $0
  StrCpy $2 $1 7
  ${If} $2 == "server="
    StrCpy $ServerAddr $1 "" 7
  ${EndIf}
  done:
FunctionEnd

Function ServerPage
  !insertmacro MUI_HEADER_TEXT "عنوان السيرفر — Adresse du serveur" "يوجد العنوان في C:\Devis23\LISEZ-MOI.txt على حاسوب السيرفر"
  nsDialogs::Create 1018
  Pop $0
  ${NSD_CreateLabel} 0 0 100% 36u "أدخل عنوان سيرفر Devis23، مثال: 192.168.1.10:4710$\r$\n(يمكن تغييره لاحقاً عند فتح البرنامج إذا تعذّر الاتصال)"
  Pop $0
  ${NSD_CreateText} 0 44u 100% 14u "$ServerAddr"
  Pop $ServerBox
  nsDialogs::Show
FunctionEnd

Function ServerLeave
  ${NSD_GetText} $ServerBox $ServerAddr
  ${If} $ServerAddr == ""
    MessageBox MB_OK|MB_ICONEXCLAMATION "أدخل عنوان السيرفر / Saisissez l'adresse du serveur"
    Abort
  ${EndIf}
FunctionEnd

Section "Devis23"
  SetOutPath "$INSTDIR"
  File /r "${LAUNCHER}/*.*"
  File "${LAUNCHER}/../icon.ico"
  FileOpen $1 "$INSTDIR\version.txt" w
  FileWrite $1 "${VERSION}"
  FileClose $1
  ${If} $ServerAddr != ""
    CreateDirectory "$LOCALAPPDATA\Devis23"
    FileOpen $1 "$LOCALAPPDATA\Devis23\client.ini" w
    FileWrite $1 "server=$ServerAddr$\r$\n"
    FileClose $1
  ${EndIf}
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$DESKTOP\Devis23.lnk" "$WINDIR\System32\wscript.exe" '"$INSTDIR\Devis23.vbs"' "$INSTDIR\icon.ico"
  CreateDirectory "$SMPROGRAMS\Devis23"
  CreateShortcut "$SMPROGRAMS\Devis23\Devis23.lnk" "$WINDIR\System32\wscript.exe" '"$INSTDIR\Devis23.vbs"' "$INSTDIR\icon.ico"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Devis23Client" "DisplayName" "Devis23"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Devis23Client" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Devis23Client" "DisplayIcon" "$INSTDIR\icon.ico"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Devis23Client" "UninstallString" '"$INSTDIR\Uninstall.exe"'
SectionEnd

Section "Uninstall"
  Delete "$DESKTOP\Devis23.lnk"
  RMDir /r "$SMPROGRAMS\Devis23"
  RMDir /r "$INSTDIR"
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Devis23Client"
SectionEnd
