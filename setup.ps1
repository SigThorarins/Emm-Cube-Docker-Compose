$ErrorActionPreference = "Stop"

Push-Location $PSScriptRoot

# -- Repository URLs --
$repos = @{
    "python-loader"             = "https://github.com/Ok2610/python-loader.git"
    "emm-cube-db"               = "https://github.com/siggi-thorarins/emm-cube-postgres-devcontainer.git"
    "PhotoCube-Server"          = "https://github.com/Ok2610/PhotoCube-Server.git"
    "MetaDataCube-Client_2024"  = "https://github.com/biado/MetaDataCube-Client_2024.git"
    "DataloaderPerfClient"      = "https://github.com/siggi-thorarins/MSC-DataloaderPerfomaceClient.git"
}

foreach ($dir in $repos.Keys) {
    $repo = $repos[$dir]
    if (Test-Path $dir) {
        Write-Host "  $dir/ already exists - skipping"
    } else {
        Write-Host "  Cloning $dir ..."
        git clone $repo $dir
    }
}

# Create .env from template if it doesn't exist
if (-not (Test-Path ".env")) {
    Copy-Item ".env.example" ".env"
    Write-Host "  Created .env from .env.example - review and adjust if needed"
}

Pop-Location

Write-Host ""
Write-Host "Setup complete. Run:  docker compose up --build"
