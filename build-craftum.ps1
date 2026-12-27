# Сборка версии сайта «Фаворит» для блока «HTML-код» конструктора Craftum.
# Оригинал (Рабочий стол\САЙТ ФАВОРИТ.html) НЕ меняется — только читается.
# Запуск:  powershell -NoProfile -ExecutionPolicy Bypass -File build-craftum.ps1
# Результат (в этой папке): favorit-craftum.html, favorit-craftum.min.html,
#                           test-host.html, test-host-min.html (имитация страницы Craftum).
# JS фрагмента лежит отдельно в favorit-app.js (если в оригинале меняется скрипт — поправить и его).

$ErrorActionPreference = 'Stop'
$here    = Split-Path -Parent $MyInvocation.MyCommand.Path
$siteDir = Split-Path -Parent $here
$src     = Join-Path ([Environment]::GetFolderPath('Desktop')) 'САЙТ ФАВОРИТ.html'
$utf8    = New-Object System.Text.UTF8Encoding $false
$inv     = [System.Globalization.CultureInfo]::InvariantCulture
$orig    = [IO.File]::ReadAllText($src, [Text.Encoding]::UTF8)

# ---------------------------------------------------------------- помощники CSS
function Find-Close([string]$s, [int]$open) {
  $depth = 0; $q = [char]0
  for ($k = $open; $k -lt $s.Length; $k++) {
    $c = $s[$k]
    if ($q -ne [char]0) { if ($c -eq $q) { $q = [char]0 }; continue }
    if ($c -eq [char]'"' -or $c -eq [char]"'") { $q = $c; continue }
    if ($c -eq [char]'{') { $depth++ }
    elseif ($c -eq [char]'}') { $depth--; if ($depth -eq 0) { return $k } }
  }
  throw "CSS: незакрытая скобка"
}

function Parse-Css([string]$s) {
  $list = New-Object System.Collections.Generic.List[object]
  $i = 0
  while ($true) {
    $open = $s.IndexOf('{', $i)
    if ($open -lt 0) { break }
    $prelude = $s.Substring($i, $open - $i).Trim()
    $close = Find-Close $s $open
    $inner = $s.Substring($open + 1, $close - $open - 1)
    if ($prelude -match '^@keyframes\s+([\w-]+)') { $list.Add(@{ T = 'kf'; Name = $Matches[1]; Inner = $inner }) }
    elseif ($prelude -match '^@(media|supports)') { $list.Add(@{ T = 'at'; Prelude = $prelude; Kids = (Parse-Css $inner) }) }
    else { $list.Add(@{ T = 'rule'; Prelude = $prelude; Inner = $inner }) }
    $i = $close + 1
  }
  return ,$list
}

function Split-Top([string]$s, [char]$sep) {
  $parts = New-Object System.Collections.Generic.List[string]
  $depth = 0; $q = [char]0; $start = 0
  for ($k = 0; $k -lt $s.Length; $k++) {
    $c = $s[$k]
    if ($q -ne [char]0) { if ($c -eq $q) { $q = [char]0 }; continue }
    if ($c -eq [char]'"' -or $c -eq [char]"'") { $q = $c; continue }
    if ($c -eq [char]'(') { $depth++ }
    elseif ($c -eq [char]')') { $depth-- }
    elseif ($c -eq $sep -and $depth -eq 0) { $parts.Add($s.Substring($start, $k - $start)); $start = $k + 1 }
  }
  $parts.Add($s.Substring($start))
  return ,$parts
}

$remEval = [System.Text.RegularExpressions.MatchEvaluator] {
  param($m)
  $v = [double]::Parse($m.Groups[1].Value, $inv) * 16
  return $v.ToString('0.##', $inv) + 'px'
}
function Convert-Rem([string]$v) { return [regex]::Replace($v, '(?<![\w.-])(\d*\.?\d+)rem\b', $remEval) }

function Convert-Selector([string]$sel) {
  $s = ([regex]::Replace($sel, '\s+', ' ')).Trim()
  if ($s.StartsWith(':root')) { return '#favorit-app' + $s.Substring(5) }
  if ($s -eq 'html' -or $s -eq 'body') { return '#favorit-app' }
  if ($s -eq '*') { return '#favorit-app, #favorit-app *' }
  return '#favorit-app ' + $s
}

function Convert-Decls([string]$inner) {
  $out = New-Object System.Collections.Generic.List[string]
  foreach ($d in (Split-Top $inner ';')) {
    $t = $d.Trim()
    if (-not $t) { continue }
    $idx = $t.IndexOf(':')
    $prop = $t.Substring(0, $idx).Trim()
    $val = $t.Substring($idx + 1).Trim()
    if (-not $prop.StartsWith('--logo')) { $val = Convert-Rem ([regex]::Replace($val, '\s+', ' ')) }
    if ($prop -match '^animation(-name)?$') {
      foreach ($n in $script:kfNames) { $val = [regex]::Replace($val, "(?<![\w-])$([regex]::Escape($n))(?![\w-])", "fav-$n") }
    }
    $out.Add("${prop}: $val")
  }
  return ,$out
}

function Write-Css($nodes, [string]$ind, [bool]$min) {
  $sb = New-Object System.Text.StringBuilder
  foreach ($n in $nodes) {
    if ($n.T -eq 'rule') {
      $sels = (Split-Top $n.Prelude ',') | ForEach-Object { Convert-Selector $_ }
      $decls = Convert-Decls $n.Inner
      if ($min) {
        $d = ($decls | ForEach-Object {
          $x = $_ -replace '^([^:]+):\s*', '$1:'
          if (-not $x.StartsWith('--logo')) { $x = $x -replace ',\s+', ',' -replace '(?<![\d.])0\.(\d)', '.$1' -replace '\s*!important', '!important' }
          $x
        }) -join ';'
        [void]$sb.Append(($sels -join ',') + '{' + $d + '}')
      } else {
        [void]$sb.Append($ind + ($sels -join (",`n" + $ind)) + " {`n")
        foreach ($d in $decls) { [void]$sb.Append("$ind  $d;`n") }
        [void]$sb.Append("$ind}`n")
      }
    } elseif ($n.T -eq 'at') {
      $pre = [regex]::Replace($n.Prelude, '\s+', ' ')
      if ($min) { [void]$sb.Append($pre + '{' + (Write-Css $n.Kids '' $true) + '}') }
      else { [void]$sb.Append("$ind$pre {`n" + (Write-Css $n.Kids ($ind + '  ') $false) + "$ind}`n") }
    } else {
      $body = Convert-Rem ([regex]::Replace($n.Inner, '\s+', ' ')).Trim()
      if ($min) { $body = $body -replace '\s*([{};:,])\s*', '$1' -replace '(?<![\d.])0\.(\d)', '.$1' }
      [void]$sb.Append("$ind@keyframes fav-$($n.Name) { $body }" + $(if ($min) { '' } else { "`n" }))
    }
  }
  return $sb.ToString()
}

# ---------------------------------------------------------------- 1. шрифты
$fontLinks = ([regex]::Matches($orig, '<link rel="(?:preconnect|stylesheet)"[^>]*fonts\.(?:googleapis|gstatic)\.com[^>]*>') | ForEach-Object { $_.Value }) -join "`n"

# ---------------------------------------------------------------- 2. стили
$css = [regex]::Match($orig, '<style>([\s\S]*?)</style>').Groups[1].Value
$css = [regex]::Replace($css, '/\*[\s\S]*?\*/', '')
$script:kfNames = @([regex]::Matches($css, '@keyframes\s+([\w-]+)') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
$tree = Parse-Css $css

# Сброс внутри блока: чужие стили Craftum (a, h2, p, button, ul, font-size у html…) не должны ломать вид.
$resetCss = @'
#favorit-app { all: initial; display: block; }
#favorit-app *, #favorit-app *::before, #favorit-app *::after { box-sizing: border-box; }
#favorit-app h1, #favorit-app h2, #favorit-app h3, #favorit-app h4 { margin: 0; padding: 0; font: inherit; color: inherit; letter-spacing: normal; text-transform: none; text-align: inherit; text-shadow: none; background: none; border: 0; }
#favorit-app p, #favorit-app ul, #favorit-app ol, #favorit-app li, #favorit-app address, #favorit-app figure { margin: 0; padding: 0; font: inherit; color: inherit; letter-spacing: inherit; text-align: inherit; }
#favorit-app ul, #favorit-app ol { list-style: none; }
#favorit-app a { color: inherit; text-decoration: none; background: none; }
#favorit-app button { margin: 0; font: inherit; color: inherit; text-transform: none; letter-spacing: normal; background: none; border: 0; box-shadow: none; }
#favorit-app img, #favorit-app svg { max-width: 100%; }
'@
# На всю ширину окна, даже если блок стоит в контейнере с отступами. --fav-sbw (ширину полосы прокрутки) ставит скрипт.
$widthCss = @'
#favorit-app { position: relative; width: calc(100vw - var(--fav-sbw, 0px)); max-width: none; margin: 0 0 0 calc(50% - 50vw + var(--fav-sbw, 0px) / 2); padding: 0; overflow-x: hidden; overflow-x: clip; }
#favorit-app:not(.fav-js) .reveal { opacity: 1; transform: none; }
'@

$cssFull = $resetCss + "`n" + (Write-Css $tree '' $false) + "`n" + $widthCss
$minify = { param($t) ($t -split "`n" | ForEach-Object { $_.Trim() }) -join '' -replace '\s*([{};,])\s*', '$1' -replace ':\s+', ':' }
$cssMinBody = Write-Css $tree '' $true
$cssMin = (& $minify $resetCss) + $cssMinBody + (& $minify $widthCss)

# ---------------------------------------------------------------- 3. разметка
$bodyStart = $orig.IndexOf('<body>') + 6
$scriptStart = $orig.LastIndexOf('<script>')
$body = $orig.Substring($bodyStart, $scriptStart - $bodyStart).Trim()
$ids = @([regex]::Matches($body, '\sid="([^"]+)"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
foreach ($id in $ids) {
  $body = $body.Replace("id=`"$id`"", "id=`"fav-$id`"").Replace("href=`"#$id`"", "href=`"#fav-$id`"").Replace("aria-controls=`"$id`"", "aria-controls=`"fav-$id`"").Replace("aria-labelledby=`"$id`"", "aria-labelledby=`"fav-$id`"").Replace("url(#$id)", "url(#fav-$id)")
}
$body = [regex]::Replace($body, 'style="([^"]*)"', [System.Text.RegularExpressions.MatchEvaluator] { param($m) 'style="' + (Convert-Rem $m.Groups[1].Value) + '"' })

# ---------------------------------------------------------------- 4. скрипт
$js = [IO.File]::ReadAllText((Join-Path $here 'favorit-app.js'), [Text.Encoding]::UTF8).Trim()
# Ссылки на мессенджеры (FAV_LINKS) и модуль чата/документов — единый источник в оригинале
$linksDecl = [regex]::Match($orig, 'var FAV_LINKS = \{[\s\S]*?\};').Value
$chatModule = [regex]::Match($orig, '// >>> CHAT-MODULE[\s\S]*?// <<< CHAT-MODULE').Value
if (-not $linksDecl -or -not $chatModule) { throw "В оригинале не найден FAV_LINKS или блок CHAT-MODULE" }
# Картинки «Истории развития» (FAV_STORY) и модуль историй — тоже из оригинала
$storyDecl = [regex]::Match($orig, 'var FAV_STORY = \{[\s\S]*?\}\s*\};').Value
$storyModule = [regex]::Match($orig, '// >>> STORY-MODULE[\s\S]*?// <<< STORY-MODULE').Value
if (-not $storyDecl -or -not $storyModule) { throw "В оригинале не найден FAV_STORY или блок STORY-MODULE" }
$js = $js.Replace('/*@FAV_LINKS@*/', $linksDecl).Replace('/*@CHAT_MODULE@*/', $chatModule).Replace('/*@FAV_STORY@*/', $storyDecl).Replace('/*@STORY_MODULE@*/', $storyModule)
# Видеоотзывы (FAV_REVIEWS) и модуль отзывов — из оригинала
$reviewsDecl = [regex]::Match($orig, 'var FAV_REVIEWS = \[[\s\S]*?\];').Value
$reviewsModule = [regex]::Match($orig, '// >>> REVIEWS-MODULE[\s\S]*?// <<< REVIEWS-MODULE').Value
if (-not $reviewsDecl -or -not $reviewsModule) { throw "В оригинале не найден FAV_REVIEWS или блок REVIEWS-MODULE" }
$js = $js.Replace('/*@FAV_REVIEWS@*/', $reviewsDecl).Replace('/*@REVIEWS_MODULE@*/', $reviewsModule)
$jsMin = ($js -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('//') }) -join "`n"

# ---------------------------------------------------------------- 5. сборка
$stamp = (Get-Date).ToString('yyyy-MM-dd HH:mm')
$head = "<!-- Сайт «Фаворит» для блока «HTML-код» Craftum. Собрано $stamp из «САЙТ ФАВОРИТ.html» скриптом build-craftum.ps1. Правьте оригинал и пересобирайте. -->"
$full = "$head`n$fontLinks`n<style>`n$cssFull</style>`n<div id=`"favorit-app`">`n$body`n</div>`n<script>`n$js`n</script>`n"

# мини-версия: без лишних комментариев и пробелов, логотип 480 px (вместо 1114 px)
$keepMarker = 'ВКЛЮЧИТЬ ПЕРЕД ПУБЛИКАЦИЕЙ'
$bodyMin = [regex]::Replace($body, '<!--((?:(?!-->)[\s\S])*)-->', [System.Text.RegularExpressions.MatchEvaluator] { param($m) if ($m.Groups[1].Value.Contains($keepMarker)) { $m.Value } else { '' } })
$bodyMin = [regex]::Replace($bodyMin, '\s+', ' ') -replace '>\s+<', '> <'
$smallLogoPath = Join-Path $siteDir 'brand\logo-original-transparent-480.webp'
if (Test-Path $smallLogoPath) {
  $small = 'data:image/webp;base64,' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($smallLogoPath))
  $cssMin = [regex]::Replace($cssMin, '--logo:url\("data:image/webp;base64,[A-Za-z0-9+/=]+"\)', ('--logo:url("' + $small + '")'))
}
$fontsMin = ($fontLinks -split "`n") -join ''
$min = "<!-- Фаворит для Craftum, мини-версия, $stamp -->$fontsMin<style>$cssMin</style><div id=`"favorit-app`">$bodyMin</div><script>$jsMin</script>"

[IO.File]::WriteAllText((Join-Path $here 'favorit-craftum.html'), $full, $utf8)
[IO.File]::WriteAllText((Join-Path $here 'favorit-craftum.min.html'), $min, $utf8)

# ---------------------------------------------------------------- 6. тестовые страницы «как в Craftum»
$hostTpl = @'
<!doctype html>
<html lang="ru">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Тест: страница Craftum + блок «Фаворит»</title>
<style>
  /* Имитация чужих стилей конструктора: сайт «Фаворит» не должен от них ломаться */
  html { font-size: 62.5%; }
  * { box-sizing: content-box; }
  body { margin: 8px; font: 1.6rem/1.2 Arial, sans-serif; color: #333; background: #eceff3; }
  h2 { font: 40px Times, serif; color: green; }
  a { color: red; }
  p { margin: 30px; }
  button { background: gray; }
  ul { list-style: disc; padding-left: 40px; }
  .craftum-header, .craftum-footer { background: #222; color: #fff; padding: 20px 40px; font: bold 18px Arial, sans-serif; }
  .craftum-container { max-width: 1200px; margin: 0 auto; padding: 0 40px; background: #fff; }
</style>
</head>
<body>
<div class="craftum-header">Craftum — шапка сайта (имитация)</div>
<div class="craftum-container">
<p>Текст Craftum до блока «HTML-код».</p>
<!-- ↓↓↓ содержимое блока «HTML-код» ↓↓↓ -->
__FRAGMENT__
<!-- ↑↑↑ конец блока ↑↑↑ -->
<p>Текст Craftum после блока.</p>
</div>
<div class="craftum-footer">Craftum — подвал сайта (имитация)</div>
</body>
</html>
'@
[IO.File]::WriteAllText((Join-Path $here 'test-host.html'), $hostTpl.Replace('__FRAGMENT__', $full), $utf8)
[IO.File]::WriteAllText((Join-Path $here 'test-host-min.html'), $hostTpl.Replace('__FRAGMENT__', $min), $utf8)

# ---------------------------------------------------------------- 7. две части для Craftum: код в <head> и код в конце <body>
$cut = $min.IndexOf('</style>') + '</style>'.Length
$partHead = $min.Substring(0, $cut)
$partBody = $min.Substring($cut)
[IO.File]::WriteAllText((Join-Path $here '1-HEAD.html'), $partHead, $utf8)
[IO.File]::WriteAllText((Join-Path $here '2-BODY.html'), $partBody, $utf8)
$check = [IO.File]::ReadAllText((Join-Path $here '1-HEAD.html'), [Text.Encoding]::UTF8) + [IO.File]::ReadAllText((Join-Path $here '2-BODY.html'), [Text.Encoding]::UTF8)
if ($check -ne $min) { throw "1-HEAD + 2-BODY не совпадают с мини-версией" }
$splitTpl = @'
<!doctype html>
<html lang="ru">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Тест: Craftum, код в head + код в конце body</title>
<style>
  /* Имитация чужих стилей конструктора */
  html { font-size: 62.5%; }
  * { box-sizing: content-box; }
  body { margin: 8px; font: 1.6rem/1.2 Times, serif; color: #333; background: #eceff3; }
  h2 { font: 40px Times, serif; color: green; }
  a { color: red; }
  p { margin: 30px; }
  button { background: gray; }
  ul { list-style: disc; padding-left: 40px; }
  .craftum-header { background: #222; color: #fff; padding: 20px 40px; font: bold 18px Arial, sans-serif; }
</style>
__HEAD__
</head>
<body>
<div class="craftum-header">Craftum — шапка сайта (имитация)</div>
<div style="padding:20px;background:#eee">Craftum page content (empty)</div>
__BODY__
</body>
</html>
'@
[IO.File]::WriteAllText((Join-Path $here 'test-split.html'), $splitTpl.Replace('__HEAD__', $partHead).Replace('__BODY__', $partBody), $utf8)

# ---------------------------------------------------------------- 8. документы для печати: ..\legal\politika.html, soglasie.html
$legalDir = Join-Path $siteDir 'legal'
New-Item -ItemType Directory -Force $legalDir | Out-Null
$legalTpl = @'
<!doctype html>
<html lang="ru">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>__TITLE__ — семейный спортивный клуб «Фаворит»</title>
<!-- Сгенерировано build-craftum.ps1 из окон документов в «САЙТ ФАВОРИТ.html». Править текст — там. -->
<style>
  body { margin: 0; background: #FFF4E8; color: #0B2655; font: 17px/1.65 "Segoe UI", Arial, sans-serif; }
  main { max-width: 760px; margin: 0 auto; padding: 28px 22px 48px; background: #FFFFFF; }
  .top { display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap; margin-bottom: 8px; font-weight: 700; color: #4B4466; }
  h1 { font-size: 26px; line-height: 1.25; margin: 10px 0 6px; }
  h3 { font-size: 18px; margin: 24px 0 6px; }
  p { margin: 8px 0; }
  ul { margin: 6px 0; padding-left: 22px; }
  li { margin: 4px 0; }
  a { color: #BF2E45; }
  .doc-date { color: #6A5F78; font-weight: 700; font-size: 15px; }
  .doc-fill { background: #FFF0C9; border-radius: 4px; padding: 0 4px; font-weight: 800; }
  .print { font: inherit; font-weight: 800; padding: 8px 16px; border-radius: 999px; border: 2px solid #F4D6C0; background: #FFFFFF; color: #0B2655; cursor: pointer; }
  @media print { body { background: #FFFFFF; } main { padding: 0; } .print, .top a { display: none; } a { color: inherit; text-decoration: none; } }
</style>
</head>
<body>
<main>
  <div class="top"><span>Семейный спортивный клуб «Фаворит», Воронеж</span><button class="print" type="button" onclick="window.print()">🖨 Распечатать</button></div>
  <h1>__TITLE__</h1>
__CONTENT__
  <p class="top"><a href="politika.html">Политика обработки персональных данных</a><a href="soglasie.html">Согласие на обработку персональных данных</a></p>
</main>
</body>
</html>
'@
foreach ($doc in @(@{ Key = 'policy'; File = 'politika.html' }, @{ Key = 'consent'; File = 'soglasie.html' })) {
  $m = [regex]::Match($orig, '<dialog[^>]*data-doc-dialog="' + $doc.Key + '"[\s\S]*?<h2[^>]*>([\s\S]*?)</h2>[\s\S]*?<div class="doc-body"[^>]*>([\s\S]*?)</div><!--/doc-body-->')
  if (-not $m.Success) { throw "Не найден документ $($doc.Key)" }
  $content = $m.Groups[2].Value.Replace('href="#doc-consent" data-doc="consent"', 'href="soglasie.html"').Replace('href="#doc-policy" data-doc="policy"', 'href="politika.html"')
  $page = $legalTpl.Replace('__TITLE__', $m.Groups[1].Value.Trim()).Replace('__CONTENT__', $content)
  [IO.File]::WriteAllText((Join-Path $legalDir $doc.File), $page, $utf8)
}

'{0}: {1:N1} КБ' -f 'favorit-craftum.html', ((Get-Item (Join-Path $here 'favorit-craftum.html')).Length / 1024)
'{0}: {1:N1} КБ, 1-HEAD {2:N1} КБ + 2-BODY {3:N1} КБ (склейка совпадает)' -f 'favorit-craftum.min.html', ((Get-Item (Join-Path $here 'favorit-craftum.min.html')).Length / 1024), ((Get-Item (Join-Path $here '1-HEAD.html')).Length / 1024), ((Get-Item (Join-Path $here '2-BODY.html')).Length / 1024)
"FAV_LINKS: " + ($linksDecl -replace '\s+', ' ')
"FAV_STORY: " + ($storyDecl -replace '\s+', ' ')
'{0}: {1:N1} КБ' -f 'favorit-craftum.min.html', ((Get-Item (Join-Path $here 'favorit-craftum.min.html')).Length / 1024)
"keyframes: " + ($script:kfNames -join ', ')
"ids: " + ($ids -join ', ')
