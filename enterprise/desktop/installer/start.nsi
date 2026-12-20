; START.exe – uruchamiany RĘCZNIE z pendrive (bez autostartu; zabezpieczenia USB Windows nie są obchodzone).
; Pozwala zainstalować wszystkie lub wybrane komponenty RENGER. Parametry: /DOUTFILE /DICON /DVERSION
Unicode true
SetCompressor /SOLID lzma
!include "MUI2.nsh"
!include "LogicLib.nsh"
Name "RENGER SECURITY ENTERPRISE"
Caption "SK NEXILIS POLAND · RENGER – instalacja komponentów"
OutFile "${OUTFILE}"
RequestExecutionLevel user
InstallDir "$TEMP\renger_start"
BrandingText "SK NEXILIS POLAND · RENGER SECURITY ENTERPRISE · By CCTVG"
VIProductVersion "${VERSION}.0"
VIAddVersionKey /LANG=1045 "ProductName" "RENGER START"
VIAddVersionKey /LANG=1045 "FileDescription" "Wybór i instalacja komponentów RENGER"
VIAddVersionKey /LANG=1045 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=1045 "LegalCopyright" "Licencja Enterprise Lifetime – SK Nexilis Poland"
VIAddVersionKey /LANG=1045 "CompanyName" "CCTVG Konrad Szewc dla SK Nexilis Poland"
!define MUI_ICON "${ICON}"
!define MUI_WELCOMEPAGE_TITLE "RENGER SECURITY ENTERPRISE"
!define MUI_WELCOMEPAGE_TEXT "SK NEXILIS POLAND$\r$\nRENGER SECURITY ENTERPRISE$\r$\nBy CCTVG$\r$\n$\r$\nWybierz komponenty do zainstalowania na tym komputerze. Każdy komponent ma osobny instalator w folderze 02_WINDOWS. Aplikacja na telefony Android jest w folderze 03_ANDROID (plik APK i kod QR)."
!define MUI_COMPONENTSPAGE_SMALLDESC
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_TEXT "Gotowe. Pierwsze uruchomienie: otwórz RENGER KONFIGURATOR SERWERA i wpisz adres projektu SK Nexilis (instrukcja w 07_DOKUMENTACJA)."
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_LANGUAGE "Polish"

Var Root
Function .onInit
  ; START.exe leży w 01_START – komponenty w ..\02_WINDOWS i ..\03_ANDROID
  GetFullPathName $Root "$EXEDIR\.."
FunctionEnd

!macro RunSetup FILE
  ${If} ${FileExists} "$Root\02_WINDOWS\${FILE}"
    DetailPrint "Uruchamiam ${FILE}…"
    ExecWait '"$Root\02_WINDOWS\${FILE}"' $0
    DetailPrint "${FILE}: zakończono (kod $0)"
  ${Else}
    MessageBox MB_ICONEXCLAMATION "Brak pliku 02_WINDOWS\${FILE}. Sprawdź zawartość pendrive."
  ${EndIf}
!macroend

Section "RENGER OCHRONA – stanowisko ochrony" SecOch
  !insertmacro RunSetup "RENGER_OCHRONA_Setup.exe"
SectionEnd
Section "RENGER MANAGER – kierownictwo (Adam, Komendant)" SecMan
  !insertmacro RunSetup "RENGER_MANAGER_Setup.exe"
SectionEnd
Section /o "KONFIGURATOR SERWERA – Administrator Studio" SecKon
  !insertmacro RunSetup "KONFIGURATOR_SERWERA_Setup.exe"
SectionEnd
Section /o "Telefony Android – pokaż APK i kod QR" SecAnd
  ${If} ${FileExists} "$Root\03_ANDROID\*.*"
    ExecShell "open" "$Root\03_ANDROID"
  ${Else}
    MessageBox MB_ICONINFORMATION "Folder 03_ANDROID nie istnieje na tym nośniku."
  ${EndIf}
SectionEnd

LangString DESC_Och 1045 "Awizacje, brama i kontrola tablic, książka służby, klucze, alarmy pożarowe, polecenia, procedury, praca offline."
LangString DESC_Man 1045 "Manager Online na komputerze: patrole, awizacje, alarmy, polecenia i kontrola wykonania, procedury, wiadomości."
LangString DESC_Kon 1045 "Administrator Studio: pierwsza konfiguracja połączenia, użytkownicy, role, 2FA, urządzenia, kopie, diagnostyka. Tylko dla Super Administratorów."
LangString DESC_And 1045 "Otwiera folder z aplikacją RENGER NFC Patrol na telefony Android (instalacja na telefonie, nie na komputerze)."
!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
  !insertmacro MUI_DESCRIPTION_TEXT ${SecOch} $(DESC_Och)
  !insertmacro MUI_DESCRIPTION_TEXT ${SecMan} $(DESC_Man)
  !insertmacro MUI_DESCRIPTION_TEXT ${SecKon} $(DESC_Kon)
  !insertmacro MUI_DESCRIPTION_TEXT ${SecAnd} $(DESC_And)
!insertmacro MUI_FUNCTION_DESCRIPTION_END
