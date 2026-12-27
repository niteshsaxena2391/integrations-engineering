# Web checks: Prettier, Stylelint and ESLint, using the tools in .standards/web.
$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath '.standards/web/node_modules')) {
    throw 'Web lint tools are not installed. Run: npm install --prefix .standards/web (dotnet restore does this too).'
}

$configDir = '.standards/web'

Write-Host '==> prettier'
npx --prefix $configDir prettier --config "$configDir/.prettierrc.json" --check "**/*.{css,js,mjs,json,md,yml,yaml}" --ignore-path .gitignore --ignore-path .prettierignore
if ($LASTEXITCODE -ne 0) { throw 'Prettier found formatting differences. Fix with: npx --prefix .standards/web prettier --config .standards/web/.prettierrc.json --write <file>' }

Write-Host '==> stylelint'
npx --prefix $configDir stylelint --config "$configDir/.stylelintrc.json" "**/*.css" --ignore-pattern "**/bin/**" --ignore-pattern "**/obj/**" --ignore-pattern "**/node_modules/**"
if ($LASTEXITCODE -ne 0) { throw 'Stylelint failed.' }

Write-Host '==> eslint'
npx --prefix $configDir eslint --config "$configDir/eslint.config.mjs" "**/*.{js,mjs}"
if ($LASTEXITCODE -ne 0) { throw 'ESLint failed.' }
