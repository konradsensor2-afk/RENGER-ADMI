; SK NEXILIS POLAND · RENGER SECURITY ENTERPRISE RC 1.5 · By CCTVG
; Jeden instalator wszystkich programów Windows (wspólny silnik Electron, wybór programów na liście).
; Parametry: /DSRC_DIR /DOUTFILE /DICON /DLICENSE /DVERSION /DARCH (x64 | ia32)
; /DONLY=manager|ochrona|serwer /DONLY_NAME="…" – instalator jednego programu, bez listy wyboru (build-osobne.sh)
Unicode true
SetCompressor /SOLID lzma
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "x64.nsh"
!include "WinVer.nsh"
!define PRODUCT "RENGER"
; /DTEST – wersja testowa: Konfiguracja, Manager i Ochrona razem, osobny folder, dane i odinstalowanie
!ifdef TEST
  !define MARKA "RENGER TEST"
  !define PRE "RENGER TEST - "
!else
  !define MARKA "RENGER"
  !define PRE "RENGER "
!endif
!define EXE "RENGER.exe"
!define UNINST_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\${MARKA} SECURITY ENTERPRISE"
!ifdef ONLY
  Name "${ONLY_NAME} ${VERSION} (${ARCH})"
  Caption "${ONLY_NAME} – instalacja (${ARCH})"
!else
  Name "RENGER SECURITY ENTERPRISE ${VERSION} (${ARCH})"
  Caption "RENGER SECURITY ENTERPRISE – instalacja (${ARCH})"
!endif
OutFile "${OUTFILE}"
InstallDir "$LOCALAPPDATA\Programs\${MARKA}\RENGER"
RequestExecutionLevel user
BrandingText "SK NEXILIS POLAND · RENGER SECURITY ENTERPRISE · By CCTVG"
VIProductVersion "${VERSION}.0"
VIAddVersionKey /LANG=1045 "ProductName" "RENGER SECURITY ENTERPRISE"
VIAddVersionKey /LANG=1045 "CompanyName" "CCTVG Konrad Szewc dla SK Nexilis Poland"
VIAddVersionKey /LANG=1045 "FileDescription" "Instalator RENGER ${VERSION} (${ARCH}): Manager, Ochrona, Administrator Studio, Server Configuration"
VIAddVersionKey /LANG=1045 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=1045 "LegalCopyright" "Licencja Enterprise Lifetime – SK Nexilis Poland"
!define MUI_ICON "${ICON}"
!define MUI_UNICON "${ICON}"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "RENGER SECURITY ENTERPRISE ${VERSION}"
!ifdef ONLY
!define MUI_WELCOMEPAGE_TEXT "SK NEXILIS POLAND$\r$\nBy CCTVG$\r$\n$\r$\nTen instalator zakłada na tym komputerze program:$\r$\n${ONLY_NAME}$\r$\n$\r$\nWymaga Windows 10 lub nowszego. Instalacja dla bieżącego użytkownika (bez uprawnień administratora). Wersja: ${ARCH}.$\r$\nPodpis cyfrowy: TESTOWY – Windows może pokazać ostrzeżenie SmartScreen."
!else
!define MUI_WELCOMEPAGE_TEXT "SK NEXILIS POLAND$\r$\nRENGER SECURITY ENTERPRISE$\r$\nBy CCTVG$\r$\n$\r$\nNa następnej stronie zaznacz programy dla tego komputera: RENGER Manager, RENGER Ochrona, RENGER Administrator Studio, RENGER Server Configuration.$\r$\n$\r$\nInstalacja dla bieżącego użytkownika (bez uprawnień administratora). Wersja: ${ARCH}.$\r$\nPodpis cyfrowy: TESTOWY – Windows może pokazać ostrzeżenie SmartScreen."
!endif
!define MUI_COMPONENTSPAGE_SMALLDESC
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_LICENSE "${LICENSE}"
!ifndef ONLY
!insertmacro MUI_PAGE_COMPONENTS
!endif
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "Polish"

; RC 1.6: serwer RENGER działa w tle. Przed zmianą plików zamykamy go porządnie (baza musi się zapisać), potem uruchamiamy ponownie.
!macro ZatrzymajSerwer un
Function ${un}ZatrzymajSerwer
  ${If} ${FileExists} "$APPDATA\${MARKA}\serwer.json"
  ${AndIf} ${FileExists} "$INSTDIR\${EXE}"
    DetailPrint "Zatrzymuję serwer RENGER…"
    Exec '"$INSTDIR\${EXE}" --app=silnik --stop'
    StrCpy $1 0
    ${DoWhile} ${FileExists} "$APPDATA\${MARKA}\serwer-dziala.json"
      Sleep 500
      IntOp $1 $1 + 1
      ${If} $1 >= 60
        ${ExitDo}
      ${EndIf}
    ${Loop}
    Sleep 1500
  ${EndIf}
FunctionEnd
!macroend
!insertmacro ZatrzymajSerwer ""
!insertmacro ZatrzymajSerwer "un."

; Wspólny silnik wszystkich programów RENGER: uruchomionego programu nie da się nadpisać
Function SprawdzZamkniecie
  ${If} ${FileExists} "$INSTDIR\${EXE}"
    ClearErrors
    FileOpen $0 "$INSTDIR\${EXE}" a
    ${If} ${Errors}
      MessageBox MB_ICONEXCLAMATION|MB_RETRYCANCEL "Program RENGER jest uruchomiony. Zamknij wszystkie okna RENGER i kliknij Ponów." /SD IDCANCEL IDRETRY ponow
      Abort
      ponow:
      Call SprawdzZamkniecie
    ${Else}
      FileClose $0
    ${EndIf}
  ${EndIf}
FunctionEnd

Function .onInit
  ${IfNot} ${AtLeastWin10}
    MessageBox MB_ICONSTOP "RENGER wymaga Windows 10 lub nowszego. Na tym komputerze program się nie uruchomi." /SD IDOK
    Abort
  ${EndIf}
  !if "${ARCH}" == "x64"
    ${IfNot} ${RunningX64}
      !ifdef ONLY
        MessageBox MB_ICONSTOP "To jest wersja 64-bitowa. Na tym komputerze (Windows 32-bitowy) użyj pliku z dopiskiem 32bit." /SD IDOK
      !else
        MessageBox MB_ICONSTOP "To jest wersja 64-bitowa (x64). Na tym komputerze (Windows 32-bit) użyj 01_WINDOWS\ia32\RENGER_SETUP_ia32.exe."
      !endif
      Abort
    ${EndIf}
  !endif
FunctionEnd

!macro Shortcut NAME KEY
  CreateShortcut "$SMPROGRAMS\${MARKA}\${NAME}.lnk" "$INSTDIR\${EXE}" "--app=${KEY}" "$INSTDIR\renger.ico"
  CreateShortcut "$DESKTOP\${NAME}.lnk" "$INSTDIR\${EXE}" "--app=${KEY}" "$INSTDIR\renger.ico"
  WriteRegStr HKCU "${UNINST_KEY}" "Program_${KEY}" "1"
!macroend

Section "-Wspólne pliki programu" SecCore
  Call ZatrzymajSerwer
  Call SprawdzZamkniecie
  SetOutPath "$INSTDIR"
  File /r "${SRC_DIR}/*"
  File "/oname=renger.ico" "${ICON}"
  WriteUninstaller "$INSTDIR\Odinstaluj.exe"
  CreateDirectory "$SMPROGRAMS\${MARKA}"
  CreateShortcut "$SMPROGRAMS\${MARKA}\Odinstaluj RENGER.lnk" "$INSTDIR\Odinstaluj.exe"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayName" "${MARKA} SECURITY ENTERPRISE (${ARCH})"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINST_KEY}" "Publisher" "CCTVG Konrad Szewc"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayIcon" "$INSTDIR\renger.ico"
  WriteRegStr HKCU "${UNINST_KEY}" "UninstallString" "$\"$INSTDIR\Odinstaluj.exe$\""
  WriteRegDWORD HKCU "${UNINST_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINST_KEY}" "NoRepair" 1
SectionEnd
; Klucz startowy: tylko gdy właściciel położył plik obok instalatora lub w głównym folderze paczki
!macro KopiujKlucz
  ${If} ${FileExists} "$EXEDIR\klucz_startowy.json"
    CopyFiles /SILENT "$EXEDIR\klucz_startowy.json" "$INSTDIR\klucz_startowy.json"
  ${ElseIf} ${FileExists} "$EXEDIR\..\..\klucz_startowy.json"
    CopyFiles /SILENT "$EXEDIR\..\..\klucz_startowy.json" "$INSTDIR\klucz_startowy.json"
  ${EndIf}
!macroend
!ifdef ONLY
Section "-${ONLY_NAME}" SecOnly
  !if "${ONLY}" == "manager"
    !insertmacro Shortcut "${PRE}MANAGER" "manager"
  !else if "${ONLY}" == "ochrona"
    !insertmacro Shortcut "${PRE}OCHRONA" "ochrona"
  !else if "${ONLY}" == "serwer"
    !insertmacro Shortcut "${PRE}SERVER CONFIGURATION" "serwer"
    !insertmacro KopiujKlucz
  !else if "${ONLY}" == "test"
    !insertmacro Shortcut "${PRE}SERVER CONFIGURATION" "serwer"
    !insertmacro Shortcut "${PRE}MANAGER" "manager"
    !insertmacro Shortcut "${PRE}OCHRONA" "ochrona"
  !else
    !error "Nieznany program: ${ONLY}"
  !endif
SectionEnd
!else
Section "RENGER Manager – kierownictwo (Adam, Komendant)" SecMan
  !insertmacro Shortcut "${PRE}MANAGER" "manager"
SectionEnd
Section "RENGER Ochrona – stanowisko przy bramie" SecOch
  !insertmacro Shortcut "${PRE}OCHRONA" "ochrona"
SectionEnd
Section /o "RENGER Administrator Studio – Super Administratorzy" SecStu
  !insertmacro Shortcut "${PRE}ADMINISTRATOR STUDIO" "studio"
SectionEnd
Section /o "RENGER Server Configuration – ludzie i serwer" SecSrv
  !insertmacro Shortcut "${PRE}SERVER CONFIGURATION" "serwer"
  !insertmacro KopiujKlucz
SectionEnd

LangString D_Man 1045 "Manager Online na komputerze: patrole, awizacje, alarmy, polecenia, procedury, raporty, wiadomości."
LangString D_Och 1045 "Awizacje, brama i kontrola tablic, książka służby, klucze, alarmy pożarowe, praca offline."
LangString D_Stu 1045 "Użytkownicy, role, 2FA, urządzenia, poczta, kopie, diagnostyka, audyt. Tylko dla Super Administratorów."
LangString D_Srv 1045 "Dodawanie ludzi (e-mail, hasło, rola), adres serwera firmowego, magazyny i kopie."
!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
  !insertmacro MUI_DESCRIPTION_TEXT ${SecMan} $(D_Man)
  !insertmacro MUI_DESCRIPTION_TEXT ${SecOch} $(D_Och)
  !insertmacro MUI_DESCRIPTION_TEXT ${SecStu} $(D_Stu)
  !insertmacro MUI_DESCRIPTION_TEXT ${SecSrv} $(D_Srv)
!insertmacro MUI_FUNCTION_DESCRIPTION_END
!endif

Section "Uninstall"
  Call un.ZatrzymajSerwer
  !ifndef TEST
  DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "RENGER Serwer"
  !endif
  Delete "$DESKTOP\${PRE}MANAGER.lnk"
  Delete "$DESKTOP\${PRE}OCHRONA.lnk"
  Delete "$DESKTOP\${PRE}ADMINISTRATOR STUDIO.lnk"
  Delete "$DESKTOP\${PRE}SERVER CONFIGURATION.lnk"
  RMDir /r "$SMPROGRAMS\${MARKA}"
  RMDir /r "$INSTDIR"
  DeleteRegKey HKCU "${UNINST_KEY}"
SectionEnd
