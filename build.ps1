$ErrorActionPreference = 'Continue'

$ws   = 'C:\Users\QuIfe\Documents\deepseek-harness\default-workspace\abr'
$jdk  = 'D:\tools\JAVA17\bin'
$bt   = "$ws\sdk\android-14"
$plat = "$ws\sdk\platforms\android-13\android.jar"
$api  = "$ws\api-82.jar"

$env:PATH = "$jdk;$env:PATH"
$env:JAVA_HOME = 'D:\tools\JAVA17'

# --- clean ---
foreach ($d in @("$ws\classes", "$ws\dexout")) {
    if (Test-Path $d) { Remove-Item $d -Recurse -Force }
}
New-Item -ItemType Directory -Path "$ws\classes" -Force | Out-Null
New-Item -ItemType Directory -Path "$ws\dexout" -Force | Out-Null

# --- 1. aapt2 link (no resources, manifest only) ---
$base = "$ws\base.apk"
if (Test-Path $base) { Remove-Item $base -Force }
& "$bt\aapt2.exe" link -o $base -I $plat --manifest "$ws\AndroidManifest.xml" --min-sdk-version 29 --target-sdk-version 33
if ($LASTEXITCODE -ne 0) { throw "aapt2 link failed" }
"aapt2 ok: $([math]::Round((Get-Item $base).Length/1KB,1)) KB"

# --- 2. javac ---
$sources = (Get-ChildItem "$ws\src" -Recurse -Filter *.java).FullName
& "$jdk\javac.exe" -encoding UTF-8 -source 8 -target 8 -nowarn `
    -cp "$plat;$api" -d "$ws\classes" $sources 2>&1 | Out-String | Write-Host
if ($LASTEXITCODE -ne 0) { throw "javac failed" }
"javac ok"

# --- 3. d8 dex ---
$classFiles = (Get-ChildItem "$ws\classes" -Recurse -Filter *.class).FullName
& "$bt\d8.bat" --lib $plat --min-api 29 --output "$ws\dexout" $classFiles 2>&1 | Out-String | Write-Host
if ($LASTEXITCODE -ne 0) { throw "d8 failed" }
$dex = "$ws\dexout\classes.dex"
if (-not (Test-Path $dex)) { throw "classes.dex not produced" }
"d8 ok: $([math]::Round((Get-Item $dex).Length/1KB,1)) KB"

# --- 4. put dex + xposed_init into apk ---
Add-Type -AssemblyName System.IO.Compression.FileSystem
$unsigned = "$ws\unsigned.apk"
Copy-Item $base $unsigned -Force
$zip = [System.IO.Compression.ZipFile]::Open($unsigned, 'Update')
[System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $dex, 'classes.dex') | Out-Null
[System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, "$ws\assets\xposed_init", 'assets/xposed_init') | Out-Null
$zip.Dispose()
"apk assembled: $([math]::Round((Get-Item $unsigned).Length/1KB,1)) KB"

# --- 5. zipalign ---
$aligned = "$ws\aligned.apk"
if (Test-Path $aligned) { Remove-Item $aligned -Force }
& "$bt\zipalign.exe" -f 4 $unsigned $aligned
if ($LASTEXITCODE -ne 0) { throw "zipalign failed" }

# --- 6. keystore ---
$ks = "$ws\debug.keystore"
if (-not (Test-Path $ks)) {
    & "$jdk\keytool.exe" -genkeypair -v -keystore $ks -storepass android -keypass android `
        -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 `
        -dname "CN=Android Debug,O=Android,C=US" 2>&1 | Out-String | Write-Host
}

# --- 7. sign ---
$final = "$ws\ABRBoost.apk"
if (Test-Path $final) { Remove-Item $final -Force }
& "$bt\apksigner.bat" sign --ks $ks --ks-pass pass:android --key-pass pass:android `
    --out $final $aligned 2>&1 | Out-String | Write-Host
if ($LASTEXITCODE -ne 0) { throw "apksigner failed" }

& "$bt\apksigner.bat" verify --print-certs $final 2>&1 | Select-Object -First 3 | Write-Host
"`nFINAL: $final  ($([math]::Round((Get-Item $final).Length/1KB,1)) KB)"
