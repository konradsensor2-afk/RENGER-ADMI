; Mały program startowy. Leży poza folderem RENGER, bo CCTVG Upgrader przed aktualizacją czeka na zamknięcie
; wszystkich programów z folderu, a serwer RENGER działa stale w tle. Serwer zatrzymuje i wznawia sam instalator.
Unicode true
!include "LogicLib.nsh"
SilentInstall silent
RequestExecutionLevel user
Name "RENGER"
OutFile "${OUTFILE}"
Icon "${ICON}"
VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "RENGER"
VIAddVersionKey "FileDescription" "RENGER"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "ProductVersion" "${VERSION}"
VIAddVersionKey "CompanyName" "CCTVG Konrad Szewc"
VIAddVersionKey "LegalCopyright" "CCTVG Konrad Szewc"
Section
  Exec '"$LOCALAPPDATA\Programs\RENGER\RENGER\RENGER.exe" --app=manager'
SectionEnd
