$path = 'C:\Users\TUF\OneDrive\Documents\New project\NewDatabase.accdb'

if (Test-Path $path) {
    Remove-Item $path -Force
}

$engine = New-Object -ComObject DAO.DBEngine.120
$null = $engine.CreateDatabase($path, ';LANGID=0x0409;CP=1252;COUNTRY=0')

if (-not (Test-Path $path)) {
    throw 'Database file was not created.'
}

Write-Output $path
