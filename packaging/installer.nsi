Unicode true
!include "MUI2.nsh"
!include "x64.nsh"
Name "A3 Workbench"
OutFile "a3-workbench-windows-x86_64-setup.exe"
RequestExecutionLevel user
InstallDir "$LOCALAPPDATA\Programs\A3 Workbench"
!define MUI_ICON "workbench.ico"
!define MUI_UNICON "workbench.ico"
!define MUI_ABORTWARNING
!insertmacro MUI_PAGE_LICENSE "payload\LICENSE"
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"
!define APPKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\A3Workbench"
Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "A3 Workbench requires 64-bit Windows."
    Abort
  ${EndIf}
FunctionEnd
Section
  SetOutPath "$INSTDIR"
  File "payload\*"
  File "workbench.ico"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\A3 Workbench.lnk" "$INSTDIR\a3-workbench.exe" "" "$INSTDIR\workbench.ico"
  CreateShortcut "$DESKTOP\A3 Workbench.lnk" "$INSTDIR\a3-workbench.exe" "" "$INSTDIR\workbench.ico"
  WriteRegStr HKCU "${APPKEY}" "DisplayName" "A3 Workbench"
  WriteRegStr HKCU "${APPKEY}" "DisplayIcon" "$INSTDIR\workbench.ico"
  WriteRegStr HKCU "${APPKEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
SectionEnd
Section "Uninstall"
  Delete "$SMPROGRAMS\A3 Workbench.lnk"
  Delete "$DESKTOP\A3 Workbench.lnk"
  DeleteRegKey HKCU "${APPKEY}"
  !include "remove-files.nsh"
  Delete "$INSTDIR\workbench.ico"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
SectionEnd
