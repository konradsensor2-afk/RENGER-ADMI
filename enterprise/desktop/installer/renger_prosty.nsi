; RENGER – jeden prosty instalator 32-bit: serwer, Manager, Ochrona i Konfiguracja serwera.
; Osoba wybiera tylko, czy ten komputer jest serwerem, czy dodatkowym stanowiskiem.
; Parametry kompilacji: /DSRC_DIR /DSTART_EXE /DOUTFILE /DICON /DLICENSE /DVERSION
; Aktualizacja: /S (tak uruchamia go CCTVG Upgrader). Rola komputera i dane zostają.
Unicode true
SetCompressor /SOLID lzma
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "nsDialogs.nsh"
!include "WinVer.nsh"
!define KLUCZ "Software\Microsoft\Windows\CurrentVersion\Uninstall\RENGER SECURITY ENTERPRISE"
!define DZIALA "$APPDATA\RENGER\serwer-dziala.json"
Name "RENGER ${VERSION}"
Caption "RENGER ${VERSION} – instalacja"
OutFile "${OUTFILE}"
InstallDir "$LOCALAPPDATA\Programs\CCTVG RENGER"
RequestExecutionLevel user
BrandingText "RENGER SECURITY ENTERPRISE · By CCTVG"
VIProductVersion "${VERSION}.0"
VIAddVersionKey /LANG=1045 "ProductName" "RENGER"
VIAddVersionKey /LANG=1045 "CompanyName" "CCTVG Konrad Szewc"
VIAddVersionKey /LANG=1045 "FileDescription" "Instalator RENGER ${VERSION} (32-bit): serwer, Manager, Ochrona"
VIAddVersionKey /LANG=1045 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=1045 "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=1045 "LegalCopyright" "CCTVG Konrad Szewc"
Var Prog      ; folder z programem
Var Rola      ; serwer | stanowisko
Var Radio
!define MUI_ICON "${ICON}"
!define MUI_UNICON "${ICON}"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "RENGER ${VERSION}"
!define MUI_WELCOMEPAGE_TEXT "Instalator założy na tym komputerze serwer RENGER, Managera, Ochronę i Konfigurację serwera.$\r$\n$\r$\nWymaga Windows 10 lub nowszego, 32- albo 64-bitowego. Prawa administratora nie są potrzebne.$\r$\n$\r$\nProgram nie ma płatnego certyfikatu, dlatego Windows może pokazać ostrzeżenie."
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_LICENSE "${LICENSE}"
Page custom RolaStrona RolaWyjdz
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_TITLE "RENGER jest zainstalowany"
!define MUI_FINISHPAGE_TEXT "$Radio"
!define MUI_FINISHPAGE_TEXT_LARGE
!define MUI_FINISHPAGE_RUN
!define MUI_FINISHPAGE_RUN_TEXT "Otwórz program teraz"
!define MUI_FINISHPAGE_RUN_FUNCTION Otworz
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "Polish"

!macro Zatrzymaj un
Function ${un}Zatrzymaj
  ${If} ${FileExists} "$APPDATA\RENGER\serwer.json"
  ${AndIf} ${FileExists} "$Prog\RENGER.exe"
  ${AndIf} ${FileExists} "${DZIALA}"
    DetailPrint "Zatrzymuję serwer RENGER, dane są zapisywane…"
    Exec '"$Prog\RENGER.exe" --app=silnik --stop'
    StrCpy $1 0
    ${DoWhile} ${FileExists} "${DZIALA}"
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
!insertmacro Zatrzymaj ""
!insertmacro Zatrzymaj "un."

; Otwarty Manager lub Ochrona blokuje pliki: prosimy okna o zamknięcie i czekamy do 20 s
Function Zamknij
  ${IfNot} ${FileExists} "$Prog\RENGER.exe"
    Return
  ${EndIf}
  ponow:
  StrCpy $1 0
  StrCpy $3 0
  ${Do}
    ClearErrors
    FileOpen $0 "$Prog\RENGER.exe" a
    ${IfNot} ${Errors}
      FileClose $0
      Return
    ${EndIf}
    ${If} $1 == 0
      DetailPrint "Zamykam otwarte okna RENGER…"
      nsExec::Exec '"$Prog\RENGER.exe" --app=manager --zamknij'
      Pop $0
      nsExec::Exec '"$Prog\RENGER.exe" --app=ochrona --zamknij'
      Pop $0
      nsExec::Exec '"$Prog\RENGER.exe" --app=serwer --zamknij'
      Pop $0
      nsExec::Exec 'taskkill /IM RENGER.exe'
      Pop $0
    ${EndIf}
    ; Aktualizacja, na którą klient się zgodził: po 10 s zamykamy zawieszone okna (ponawiamy do skutku). Serwer musi być już zatrzymany.
    ${If} $1 >= 20
    ${AndIf} ${Silent}
    ${AndIfNot} ${FileExists} "${DZIALA}"
      nsExec::Exec 'taskkill /F /IM RENGER.exe'
      Pop $0
    ${ElseIf} $1 >= 20
    ${AndIf} ${Silent}
      Call Zatrzymaj   ; otwarty program zdążył ponownie uruchomić serwer
      StrCpy $1 24
      IntOp $3 $3 + 1
      ${If} $3 >= 3
        ${ExitDo}
      ${EndIf}
    ${EndIf}
    Sleep 500
    IntOp $1 $1 + 1
  ${LoopUntil} $1 >= 60
  MessageBox MB_ICONEXCLAMATION|MB_RETRYCANCEL "Program RENGER jest nadal otwarty. Zamknij jego okna i kliknij Ponów." /SD IDCANCEL IDRETRY ponow
  Call Wznow
  SetErrorLevel 2
  Quit
FunctionEnd

; Uruchamia serwer w tle i czeka, aż się zgłosi (pierwsze zakładanie bazy trwa do 2 minut)
Function Wznow
  ${IfNot} ${FileExists} "$Prog\RENGER.exe"
    Return
  ${EndIf}
  ${If} $Rola != "serwer"
  ${AndIfNot} ${FileExists} "$APPDATA\RENGER\serwer.json"
    Return
  ${EndIf}
  ${If} ${FileExists} "$APPDATA\RENGER\polaczenie.json"
  ${AndIfNot} ${FileExists} "$APPDATA\RENGER\serwer.json"
    Return   ; ten komputer łączy się już z serwerem na innym komputerze
  ${EndIf}
  DetailPrint "Uruchamiam serwer RENGER. Za pierwszym razem trwa to do 2 minut…"
  Delete "${DZIALA}"
  Exec '"$Prog\RENGER.exe" --app=silnik --zaloz'
  StrCpy $1 0
  ${DoUntil} ${FileExists} "${DZIALA}"
    Sleep 500
    IntOp $1 $1 + 1
    ${If} $1 >= 240
      DetailPrint "Serwer jeszcze się uruchamia. Szczegóły: $APPDATA\RENGER\serwer.log"
      ${ExitDo}
    ${EndIf}
  ${Loop}
FunctionEnd

Function .onInit
  ${IfNot} ${AtLeastWin10}
    MessageBox MB_ICONSTOP "RENGER wymaga Windows 10 lub nowszego." /SD IDOK
    SetErrorLevel 3
    Quit
  ${EndIf}
  StrCpy $Prog "$LOCALAPPDATA\Programs\RENGER\RENGER"
  ReadRegStr $Rola HKCU "${KLUCZ}" "Rola"
  ${If} $Rola == ""
    StrCpy $Rola "serwer"
    ${If} ${FileExists} "$APPDATA\RENGER\polaczenie.json"
    ${AndIfNot} ${FileExists} "$APPDATA\RENGER\serwer.json"
      StrCpy $Rola "stanowisko"
    ${EndIf}
  ${EndIf}
FunctionEnd
Function un.onInit
  StrCpy $Prog "$LOCALAPPDATA\Programs\RENGER\RENGER"
FunctionEnd

Function RolaStrona
  !insertmacro MUI_HEADER_TEXT "Do czego będzie ten komputer?" "Pierwszy komputer w firmie wybierz jako serwer."
  nsDialogs::Create 1018
  Pop $0
  ${NSD_CreateRadioButton} 0 4u 100% 12u "To jest serwer (główny komputer)"
  Pop $Radio
  ${NSD_CreateLabel} 14u 18u 280u 26u "Zapisuje dane i działa w tle. Inne komputery i telefony łączą się z nim w sieci firmy. Musi być stale włączony."
  Pop $0
  ${NSD_CreateRadioButton} 0 54u 100% 12u "To jest dodatkowe stanowisko"
  Pop $2
  ${NSD_CreateLabel} 14u 68u 280u 26u "Manager i Ochrona połączą się z serwerem, który działa już na innym komputerze."
  Pop $0
  ${If} $Rola == "stanowisko"
    ${NSD_Check} $2
  ${Else}
    ${NSD_Check} $Radio
  ${EndIf}
  nsDialogs::Show
FunctionEnd
Function RolaWyjdz
  ${NSD_GetState} $Radio $0
  ${If} $0 == ${BST_CHECKED}
    StrCpy $Rola "serwer"
  ${Else}
    StrCpy $Rola "stanowisko"
  ${EndIf}
FunctionEnd

Function Otworz
  ${If} $Rola == "serwer"
    Exec '"$Prog\RENGER.exe" --app=serwer'
  ${Else}
    Exec '"$Prog\RENGER.exe" --app=ochrona'
  ${EndIf}
FunctionEnd

!macro Skrot NAZWA APP
  CreateShortcut "$SMPROGRAMS\RENGER\${NAZWA}.lnk" "$Prog\RENGER.exe" "--app=${APP}" "$INSTDIR\renger.ico"
  CreateShortcut "$DESKTOP\${NAZWA}.lnk" "$Prog\RENGER.exe" "--app=${APP}" "$INSTDIR\renger.ico"
  WriteRegStr HKCU "${KLUCZ}" "Program_${APP}" "1"
!macroend

Section "RENGER"
  Call Zatrzymaj
  Call Zamknij
  RMDir /r "$Prog\resources"
  SetOutPath "$Prog"
  File /r "${SRC_DIR}/*"
  Delete "$Prog\Odinstaluj.exe"
  SetOutPath "$INSTDIR"
  File "/oname=RENGER Start.exe" "${START_EXE}"
  File "/oname=renger.ico" "${ICON}"
  FileOpen $0 "$INSTDIR\wersja.txt" w
  FileWrite $0 "${VERSION}"
  FileClose $0
  WriteUninstaller "$INSTDIR\Odinstaluj.exe"
  CreateDirectory "$SMPROGRAMS\RENGER"
  CreateShortcut "$SMPROGRAMS\RENGER\Odinstaluj RENGER.lnk" "$INSTDIR\Odinstaluj.exe"
  !insertmacro Skrot "RENGER MANAGER" "manager"
  !insertmacro Skrot "RENGER OCHRONA" "ochrona"
  ${If} $Rola == "serwer"
    !insertmacro Skrot "RENGER SERVER CONFIGURATION" "serwer"
  ${EndIf}
  WriteRegStr HKCU "${KLUCZ}" "DisplayName" "RENGER"
  WriteRegStr HKCU "${KLUCZ}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${KLUCZ}" "Publisher" "CCTVG Konrad Szewc"
  WriteRegStr HKCU "${KLUCZ}" "DisplayIcon" "$INSTDIR\RENGER Start.exe"
  WriteRegStr HKCU "${KLUCZ}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${KLUCZ}" "UninstallString" "$\"$INSTDIR\Odinstaluj.exe$\""
  WriteRegStr HKCU "${KLUCZ}" "Rola" "$Rola"
  WriteRegDWORD HKCU "${KLUCZ}" "NoModify" 1
  WriteRegDWORD HKCU "${KLUCZ}" "NoRepair" 1
  Call Wznow
  ; Zapora: bez tej zgody telefony i inne komputery nie połączą się z serwerem. Dostęp tylko z sieci lokalnej.
  ${If} $Rola == "serwer"
  ${AndIfNot} ${Silent}
    MessageBox MB_YESNO|MB_ICONQUESTION "Czy z serwerem mają się łączyć telefony i inne komputery w firmie?$\r$\n$\r$\nJeśli tak, Windows zapyta o zgodę administratora na zmianę zapory. Dostęp będzie tylko z sieci firmy." /SD IDNO IDNO bez_zapory
    ExecShellWait "runas" "$SYSDIR\netsh.exe" 'advfirewall firewall add rule name="RENGER Serwer" dir=in action=allow program="$Prog\RENGER.exe" remoteip=localsubnet profile=any enable=yes' SW_HIDE
    bez_zapory:
  ${EndIf}
  ${If} $Rola == "serwer"
    StrCpy $Radio "Login: superadmin$\r$\nHasło: superadmin123$\r$\n$\r$\nZaloguj się w RENGER SERVER CONFIGURATION i ustaw kod 2FA. Po aktualizacji loguj się tak jak dotąd."
  ${Else}
    StrCpy $Radio "Otwórz RENGER OCHRONA albo MANAGER, wybierz serwer z listy i porównaj jego kod. Potem zaloguj się swoim loginem."
  ${EndIf}
SectionEnd

Section "Uninstall"
  Call un.Zatrzymaj
  nsExec::Exec 'taskkill /IM RENGER.exe'
  Pop $0
  Sleep 2000
  DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "RENGER Serwer"
  Delete "$DESKTOP\RENGER MANAGER.lnk"
  Delete "$DESKTOP\RENGER OCHRONA.lnk"
  Delete "$DESKTOP\RENGER SERVER CONFIGURATION.lnk"
  RMDir /r "$SMPROGRAMS\RENGER"
  RMDir /r "$Prog"
  RMDir /r "$INSTDIR"
  DeleteRegKey HKCU "${KLUCZ}"
  MessageBox MB_ICONINFORMATION "RENGER został odinstalowany. Dane serwera zostały w folderze:$\r$\n$LOCALAPPDATA\RENGER-dane" /SD IDOK
SectionEnd
