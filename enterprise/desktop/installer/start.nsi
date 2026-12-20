; SK NEXILIS POLAND · RENGER SECURITY ENTERPRISE RC 1.3 · By CCTVG
; START_RENGER.exe – kreator instalacji z pendrive'a (uruchamiany RĘCZNIE, bez autostartu; zabezpieczenia USB Windows nie są obchodzone).
; Leży w katalogu głównym paczki; komponenty: 01_WINDOWS\x64|ia32 (RENGER_SETUP_<arch>.exe), 02_ANDROID, 03_SERVER, 04_SERVER_CONFIGURATION, 05_DOKUMENTACJA,
; 06_FILMY_INSTRUKTAZOWE, 10_BACKUP. Nic nie jest pobierane z internetu. Parametry: /DOUTFILE /DICON /DVERSION
Unicode true
SetCompressor /SOLID lzma
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "nsDialogs.nsh"
!include "x64.nsh"
Name "RENGER SECURITY ENTERPRISE RC 1.3"
Caption "SK NEXILIS POLAND · RENGER – kreator instalacji"
OutFile "${OUTFILE}"
RequestExecutionLevel user
InstallDir "$TEMP\renger_start"
BrandingText "SK NEXILIS POLAND · RENGER SECURITY ENTERPRISE · By CCTVG"
VIProductVersion "${VERSION}.0"
VIAddVersionKey /LANG=1045 "ProductName" "START_RENGER"
VIAddVersionKey /LANG=1045 "FileDescription" "Kreator instalacji RENGER RC 1.3 Enterprise Multi-Server Edition"
VIAddVersionKey /LANG=1045 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=1045 "CompanyName" "CCTVG Konrad Szewc dla SK Nexilis Poland"
VIAddVersionKey /LANG=1045 "LegalCopyright" "Licencja Enterprise Lifetime – SK Nexilis Poland"
!define MUI_ICON "${ICON}"
!define MUI_WELCOMEPAGE_TITLE "RENGER SECURITY ENTERPRISE RC 1.3"
!define MUI_WELCOMEPAGE_TEXT "SK NEXILIS POLAND$\r$\nRENGER SECURITY ENTERPRISE · Enterprise Multi-Server Edition$\r$\nBy CCTVG$\r$\n$\r$\nKreator prowadzi przez instalację programów Windows, aplikacji Android, konfigurację serwera (Supabase Cloud, serwer własny, tryb hybrydowy), magazynów plików, diagnostykę, dokumentację oraz kopie zapasowe.$\r$\n$\r$\nWszystko jest na tym nośniku – nic nie jest pobierane z internetu.$\r$\nPliki nie są podpisane komercyjnym certyfikatem – Windows może pokazać ostrzeżenie SmartScreen (sprawdź sumy SHA256SUMS.txt)."
!insertmacro MUI_PAGE_WELCOME
Page custom MenuPage MenuLeave
!insertmacro MUI_LANGUAGE "Polish"

Var Root
Var Arch
Var Dlg
Var Info

Function .onInit
  StrCpy $Root "$EXEDIR"
  ${If} ${RunningX64}
    StrCpy $Arch "x64"
  ${Else}
    StrCpy $Arch "ia32"
  ${EndIf}
FunctionEnd

; Jeden instalator RENGER_SETUP_<arch>.exe – na liście zaznacz wskazany program (PROG)
!macro RunSetup PROG
  ${If} ${FileExists} "$Root\01_WINDOWS\$Arch\RENGER_SETUP_$Arch.exe"
    MessageBox MB_ICONINFORMATION "Otworzy się instalator RENGER ($Arch). Na liście programów zaznacz: ${PROG}."
    ExecWait '"$Root\01_WINDOWS\$Arch\RENGER_SETUP_$Arch.exe"' $0
    ${NSD_SetText} $Info "Instalator RENGER ($Arch): zakończono (kod $0)."
  ${Else}
    MessageBox MB_ICONEXCLAMATION "Brak pliku 01_WINDOWS\$Arch\RENGER_SETUP_$Arch.exe. Sprawdź nośnik (SHA256SUMS.txt)."
  ${EndIf}
!macroend
!macro OpenPath REL
  ${If} ${FileExists} "$Root\${REL}"
    ExecShell "open" "$Root\${REL}"
  ${Else}
    MessageBox MB_ICONEXCLAMATION "Brak: ${REL}"
  ${EndIf}
!macroend

Function MenuPage
  !insertmacro MUI_HEADER_TEXT "Co chcesz zrobić?" "Komputer: Windows $Arch. Każdy krok można uruchomić osobno i wielokrotnie."
  nsDialogs::Create 1018
  Pop $Dlg
  ${If} $Dlg == error
    Abort
  ${EndIf}
  ${NSD_CreateButton} 0u 0u 148u 15u "1. Instalacja RENGER Manager"
  Pop $0
  ${NSD_OnClick} $0 OnManager
  ${NSD_CreateButton} 152u 0u 148u 15u "2. Instalacja RENGER Ochrona"
  Pop $0
  ${NSD_OnClick} $0 OnOchrona
  ${NSD_CreateButton} 0u 18u 148u 15u "3. Instalacja Administrator Studio"
  Pop $0
  ${NSD_OnClick} $0 OnStudio
  ${NSD_CreateButton} 152u 18u 148u 15u "4. RENGER NFC Patrol (Android)"
  Pop $0
  ${NSD_OnClick} $0 OnAndroid
  ${NSD_CreateButton} 0u 36u 148u 15u "5. Konfiguracja Supabase Cloud"
  Pop $0
  ${NSD_OnClick} $0 OnCloud
  ${NSD_CreateButton} 152u 36u 148u 15u "6. Instalacja lokalnego serwera"
  Pop $0
  ${NSD_OnClick} $0 OnLocalServer
  ${NSD_CreateButton} 0u 54u 148u 15u "7. Konfiguracja trybu hybrydowego"
  Pop $0
  ${NSD_OnClick} $0 OnHybrid
  ${NSD_CreateButton} 152u 54u 148u 15u "8. Konfiguracja magazynów plików"
  Pop $0
  ${NSD_OnClick} $0 OnStorage
  ${NSD_CreateButton} 0u 72u 148u 15u "9. Diagnostyka systemu"
  Pop $0
  ${NSD_OnClick} $0 OnDiag
  ${NSD_CreateButton} 152u 72u 148u 15u "10. Dokumentacja i filmy"
  Pop $0
  ${NSD_OnClick} $0 OnDocs
  ${NSD_CreateButton} 0u 90u 148u 15u "11. Kopie zapasowe i przywracanie"
  Pop $0
  ${NSD_OnClick} $0 OnBackup
  ${NSD_CreateButton} 152u 90u 148u 15u "Sprawdź sumy SHA-256 nośnika"
  Pop $0
  ${NSD_OnClick} $0 OnVerify
  ${NSD_CreateLabel} 0u 112u 300u 24u "Kolejność dla nowego wdrożenia: 6 lub 5 (serwer) → 3 i 8 (Administrator Studio, magazyny) → 1 i 2 (stanowiska) → 4 (telefony)."
  Pop $Info
  nsDialogs::Show
FunctionEnd
Function MenuLeave
FunctionEnd

Function OnManager
  !insertmacro RunSetup "RENGER Manager"
FunctionEnd
Function OnOchrona
  !insertmacro RunSetup "RENGER Ochrona"
FunctionEnd
Function OnStudio
  !insertmacro RunSetup "RENGER Administrator Studio"
FunctionEnd
Function OnAndroid
  ; APK + kod QR do zabezpieczonego źródła (link czasowy z Administrator Studio) + instrukcja
  !insertmacro OpenPath "02_ANDROID"
FunctionEnd
Function OnCloud
  !insertmacro OpenPath "05_DOKUMENTACJA\03_Konfiguracja_Supabase_Cloud.pdf"
FunctionEnd
Function OnLocalServer
  MessageBox MB_ICONINFORMATION "Serwer RENGER (Supabase Self-Hosted) instaluje się na serwerze Linux lub maszynie wirtualnej (także Hyper-V na Windows Server).$\r$\nOtwieram folder 03_SERVER i instrukcję dla informatyka."
  !insertmacro OpenPath "03_SERVER"
  !insertmacro OpenPath "05_DOKUMENTACJA\04_Instalacja_serwera_lokalnego.pdf"
FunctionEnd
Function OnHybrid
  !insertmacro OpenPath "05_DOKUMENTACJA\06_Tryb_hybrydowy.pdf"
  Call OnStorage
FunctionEnd
Function OnStorage
  ${If} ${FileExists} "$LOCALAPPDATA\Programs\RENGER\RENGER\RENGER.exe"
    Exec '"$LOCALAPPDATA\Programs\RENGER\RENGER\RENGER.exe" --app=serwer'
  ${Else}
    !insertmacro RunSetup "RENGER Server Configuration"
  ${EndIf}
FunctionEnd
Function OnDiag
  ${If} ${FileExists} "$Root\04_SERVER_CONFIGURATION\diagnostyka.ps1"
    ExecWait 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$Root\04_SERVER_CONFIGURATION\diagnostyka.ps1"'
  ${Else}
    MessageBox MB_ICONEXCLAMATION "Brak 04_SERVER_CONFIGURATION\diagnostyka.ps1"
  ${EndIf}
FunctionEnd
Function OnDocs
  !insertmacro OpenPath "05_DOKUMENTACJA"
  !insertmacro OpenPath "06_FILMY_INSTRUKTAZOWE"
FunctionEnd
Function OnBackup
  !insertmacro OpenPath "05_DOKUMENTACJA\09_Kopie_zapasowe_i_przywracanie.pdf"
FunctionEnd
Function OnVerify
  ${If} ${FileExists} "$Root\04_SERVER_CONFIGURATION\sprawdz_sumy.ps1"
    ExecWait 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$Root\04_SERVER_CONFIGURATION\sprawdz_sumy.ps1" -Root "$Root"'
  ${Else}
    MessageBox MB_ICONEXCLAMATION "Brak 04_SERVER_CONFIGURATION\sprawdz_sumy.ps1"
  ${EndIf}
FunctionEnd


Section "-main"
SectionEnd
