$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $projectRoot

$javaRoot = Get-ChildItem "C:\src\jdk21" -Directory -ErrorAction SilentlyContinue |
  Select-Object -First 1 -ExpandProperty FullName
if ($javaRoot) {
  $env:JAVA_HOME = $javaRoot
  $env:Path = "$javaRoot\bin;$env:Path"
}

$firebase = "C:\Users\$env:USERNAME\AppData\Roaming\npm\firebase.cmd"
if (-not (Test-Path $firebase)) {
  throw "Firebase CLI was not found at $firebase"
}

$firebaseJob = Start-Job -ScriptBlock {
  param($firebase, $projectRoot)
  Set-Location $projectRoot
  & $firebase emulators:start --project demo-mental-zen --only auth,firestore,storage,functions
} -ArgumentList $firebase, $projectRoot

Start-Sleep -Seconds 12

try {
  & "C:\src\flutter\bin\flutter.bat" run -d chrome
} finally {
  Stop-Job $firebaseJob -ErrorAction SilentlyContinue
  Remove-Job $firebaseJob -Force -ErrorAction SilentlyContinue
}
