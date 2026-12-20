; SK NEXILIS POLAND · RENGER SECURITY ENTERPRISE · By CCTVG
; Instalator komponentu Windows (x64 lub ia32). Parametry: /DPRODUCT /DEXE_NAME /DSRC_DIR /DOUTFILE /DICON /DLICENSE /DVERSION /DARCH
Unicode true
SetCompressor /SOLID lzma
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "x64.nsh"
!ifndef ARCH
  !define ARCH "ia32"
!endif
Name "${PRODUCT}"
Caption "${PRODUCT} – instalacja"
OutFile "${OUTFILE}"
InstallDir "$LOCALAPPDATA\Programs\RENGER\${PRODUCT}"
RequestExecutionLevel user
BrandingText "SK NEXILIS POLAND · RENGER SECURITY ENTERPRISE · By CCTVG"
VIProductVersion "${VERSION}.0"
VIAddVersionKey /LANG=1045 "ProductName" "${PRODUCT}"
VIAddVersionKey /LANG=1045 "CompanyName" "CCTVG Konrad Szewc dla SK Nexilis Poland"
VIAddVersionKey /LANG=1045 "FileDescription" "Instalator ${PRODUCT} (${ARCH})"
VIAddVersionKey /LANG=1045 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=1045 "LegalCopyright" "Licencja Enterprise Lifetime – SK Nexilis Poland"
!define MUI_ICON "${ICON}"
!define MUI_UNICON "${ICON}"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "${PRODUCT}"
!define MUI_WELCOMEPAGE_TEXT "SK NEXILIS POLAND$\r$\nRENGER SECURITY ENTERPRISE$\r$\nBy CCTVG$\r$\n$\r$\nProgram zostanie zainstalowany dla bieżącego użytkownika Windows (bez uprawnień administratora).$\r$\n$\r$\nInstalator nie jest podpisany cyfrowo – Windows może wyświetlić ostrzeżenie SmartScreen."
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_LICENSE "${LICENSE}"
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_RUN "$INSTDIR\${EXE_NAME}"
!define MUI_FINISHPAGE_RUN_TEXT "Uruchom ${PRODUCT}"
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "Polish"
!define UNINST_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\RENGER ${PRODUCT}"

Function .onInit
  !if "${ARCH}" == "x64"
    ${IfNot} ${RunningX64}
      MessageBox MB_ICONSTOP "To jest wersja 64-bitowa (x64). Na tym komputerze (Windows 32-bit) użyj instalatora z folderu ia32."
      Abort
    ${EndIf}
  !endif
FunctionEnd

Section "Program" SecMain
  SectionIn RO
  SetOutPath "$INSTDIR"
  File /r "${SRC_DIR}/*"
  File "/oname=renger.ico" "${ICON}"
  WriteUninstaller "$INSTDIR\Odinstaluj.exe"
  CreateDirectory "$SMPROGRAMS\RENGER"
  CreateShortcut "$SMPROGRAMS\RENGER\${PRODUCT}.lnk" "$INSTDIR\${EXE_NAME}" "" "$INSTDIR\renger.ico"
  CreateShortcut "$SMPROGRAMS\RENGER\Odinstaluj ${PRODUCT}.lnk" "$INSTDIR\Odinstaluj.exe"
  CreateShortcut "$DESKTOP\${PRODUCT}.lnk" "$INSTDIR\${EXE_NAME}" "" "$INSTDIR\renger.ico"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayName" "${PRODUCT} (RENGER SECURITY ENTERPRISE)"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINST_KEY}" "Publisher" "CCTVG Konrad Szewc"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayIcon" "$INSTDIR\renger.ico"
  WriteRegStr HKCU "${UNINST_KEY}" "UninstallString" "$\"$INSTDIR\Odinstaluj.exe$\""
  WriteRegDWORD HKCU "${UNINST_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINST_KEY}" "NoRepair" 1
SectionEnd

Section "Uninstall"
  Delete "$DESKTOP\${PRODUCT}.lnk"
  Delete "$SMPROGRAMS\RENGER\${PRODUCT}.lnk"
  Delete "$SMPROGRAMS\RENGER\Odinstaluj ${PRODUCT}.lnk"
  RMDir "$SMPROGRAMS\RENGER"
  RMDir /r "$INSTDIR"
  DeleteRegKey HKCU "${UNINST_KEY}"
SectionEnd
