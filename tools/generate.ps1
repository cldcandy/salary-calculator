# 연봉별 실수령액 페이지 생성기
# 사용법 (PowerShell):  ./tools/generate.ps1
# 요율이 바뀌면 아래 $Rates 값과 calculator.js 값을 함께 고친 뒤 다시 실행하세요.
$ErrorActionPreference = 'Stop'
$Root  = Split-Path $PSScriptRoot -Parent
$Base  = 'https://salary-calculator-opal-six.vercel.app'
$Utf8  = New-Object System.Text.UTF8Encoding($false)
$KO    = [Globalization.CultureInfo]'ko-KR'
$Today = (Get-Date).ToString('yyyy-MM-dd')

$Rates = @{
  PensionRate = 0.0475; PensionMin = 410000; PensionMax = 6590000
  Health = 0.03595; Care = 0.1314; Employment = 0.009
  MinWageHourly = 10320   # 2026년 최저시급
}
$Nontax = 200000          # 기본 가정: 월 식대 비과세 20만원

# 연봉 목록 (만원 단위)
$Salaries = @(for ($s = 2000; $s -le 10000; $s += 100) { $s }) + @(for ($s = 10500; $s -le 15000; $s += 500) { $s })

function Round-Js([double]$x) { [math]::Floor($x + 0.5) }   # JS Math.round 와 동일
function Format-Num([double]$x) { $x.ToString('N0', $KO) }
function Format-Man([int]$s) {    # 3500 -> "3,500만원", 10500 -> "1억 500만원"
  if ($s -ge 10000) {
    $e = [math]::Floor($s / 10000); $r = $s % 10000
    if ($r -eq 0) { "${e}억원" } else { "${e}억 $(Format-Num $r)만원" }
  } else { "$(Format-Num $s)만원" }
}

# calculator.js 의 calcIncomeTax 와 같은 계산
function Get-IncomeTax([double]$salary, [double]$nontax, [int]$dep) {
  $taxable = [math]::Max($salary - $nontax * 12, 0)
  if     ($taxable -le 5000000)   { $wd = $taxable * 0.70 }
  elseif ($taxable -le 15000000)  { $wd = 3500000 + ($taxable - 5000000) * 0.40 }
  elseif ($taxable -le 45000000)  { $wd = 7500000 + ($taxable - 15000000) * 0.15 }
  elseif ($taxable -le 100000000) { $wd = 12000000 + ($taxable - 45000000) * 0.05 }
  else                            { $wd = 14750000 + ($taxable - 100000000) * 0.02 }
  $wd = [math]::Min($wd, 20000000)
  $base = [math]::Max(($taxable - $wd) - [math]::Min($dep, 6) * 1500000, 0)
  if     ($base -le 14000000)  { $tax = $base * 0.06;                          $bracket = 6 }
  elseif ($base -le 50000000)  { $tax = 840000 + ($base - 14000000) * 0.15;    $bracket = 15 }
  elseif ($base -le 88000000)  { $tax = 6240000 + ($base - 50000000) * 0.24;   $bracket = 24 }
  elseif ($base -le 150000000) { $tax = 15360000 + ($base - 88000000) * 0.35;  $bracket = 35 }
  else                         { $tax = 37060000 + ($base - 150000000) * 0.38; $bracket = 38 }
  if ($tax -le 1300000) { $credit = $tax * 0.55 } else { $credit = 715000 + ($tax - 1300000) * 0.30 }
  if ($taxable -le 33000000) { $lim = 740000 } elseif ($taxable -le 70000000) { $lim = 660000 } else { $lim = 500000 }
  $credit = [math]::Min($credit, $lim)
  [pscustomobject]@{ Tax = [math]::Max($tax - $credit, 0); Bracket = $bracket }
}

function Get-Net([int]$man, [int]$dep = 1) {
  $salary = [double]$man * 10000
  $gross = Round-Js ($salary / 12)
  $mt = [math]::Max($gross - $Nontax, 0)
  $pension = Round-Js ([math]::Min([math]::Max($mt, $Rates.PensionMin), $Rates.PensionMax) * $Rates.PensionRate)
  $health = Round-Js ($mt * $Rates.Health)
  $care = Round-Js ($health * $Rates.Care)
  $emp = Round-Js ($mt * $Rates.Employment)
  $it = Get-IncomeTax $salary $Nontax $dep
  $mTax = Round-Js ($it.Tax / 12)
  $local = Round-Js ($mTax * 0.10)
  $total = $pension + $health + $care + $emp + $mTax + $local
  $net = $gross - $total
  [pscustomobject]@{
    Man = $man; Gross = $gross; Pension = $pension; Health = $health; Care = $care; Emp = $emp
    Tax = $mTax; Local = $local; Total = $total; Net = $net; Yearly = $net * 12
    Ratio = [math]::Round($net / $gross * 100, 1); Bracket = $it.Bracket
  }
}

function Save-Page([string]$rel, [string]$text) {
  $p = Join-Path $Root $rel
  New-Item -ItemType Directory -Force (Split-Path $p) | Out-Null
  [IO.File]::WriteAllText($p, $text.Replace("`r`n", "`n"), $Utf8)
}

$Analytics = @'
  <script>window.va = window.va || function () { (window.vaq = window.vaq || []).push(arguments); };</script>
  <script defer src="/_vercel/insights/script.js"></script>
'@

function New-Head([string]$title, [string]$desc, [string]$url, [string]$prefix, [string]$jsonld) {
@"
<!DOCTYPE html>
<html lang="ko">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>$title</title>
  <meta name="description" content="$desc" />
  <link rel="canonical" href="$url" />
  <meta property="og:title" content="$title" />
  <meta property="og:description" content="$desc" />
  <meta property="og:type" content="article" />
  <meta property="og:url" content="$url" />
  <script type="application/ld+json">
$jsonld
  </script>
  <link rel="preconnect" href="https://fonts.googleapis.com" />
  <link href="https://fonts.googleapis.com/css2?family=Noto+Sans+KR:wght@400;500;700;900&display=swap" rel="stylesheet" />
  <link rel="stylesheet" href="${prefix}style.css" />
  <link rel="stylesheet" href="${prefix}pages.css" />
$Analytics
</head>
"@
}

function New-Foot([string]$prefix) {
@"
  <footer>
    <div class="container">
      <p>2026년 요율 기준 참고용 계산입니다. 월 비과세 식대 20만원을 가정했으며, 실제 공제액은 회사의 원천징수 방식과 개인 공제 항목에 따라 다를 수 있습니다.</p>
      <p class="footer-links"><a href="${prefix}index.html">계산기</a> · <a href="${prefix}salary-table.html">연봉 실수령액표</a> · <a href="${prefix}about.html">사이트 소개</a> · <a href="${prefix}privacy.html">개인정보처리방침</a> · <a href="${prefix}contact.html">문의하기</a></p>
    </div>
  </footer>
</body>
</html>
"@
}

function New-Faq($pairs) {
  $items = ($pairs | ForEach-Object {
    "      { `"@type`": `"Question`", `"name`": `"$($_[0])`", `"acceptedAnswer`": { `"@type`": `"Answer`", `"text`": `"$($_[1])`" } }"
  }) -join ",`n"
  "  {`n    `"@context`": `"https://schema.org`",`n    `"@type`": `"FAQPage`",`n    `"mainEntity`": [`n$items`n    ]`n  }"
}

$MinMonthly = $Rates.MinWageHourly * 209
$all = @{}; foreach ($s in $Salaries) { $all[$s] = Get-Net $s }

# ===== 연봉별 페이지 =====
for ($i = 0; $i -lt $Salaries.Count; $i++) {
  $s = $Salaries[$i]; $r = $all[$s]; $label = Format-Man $s
  $url = "$Base/salary/$s.html"
  $title = "연봉 ${label} 실수령액 2026 — 월 $(Format-Num $r.Net)원 | 세후 월급·공제 내역"
  $desc = "2026년 연봉 ${label}의 월 실수령액은 약 $(Format-Num $r.Net)원(연 $(Format-Num $r.Yearly)원)입니다. 국민연금·건강보험·고용보험·소득세 공제 내역과 부양가족별 실수령액을 확인하세요."

  $d = 1..4 | ForEach-Object { Get-Net $s $_ }
  $up = Get-Net ($s + 100)
  $raiseGain = $up.Net - $r.Net
  $hourly = Round-Js ($r.Gross / 209)

  $faq = @(
    ,@("연봉 ${label} 월급 실수령액은 얼마인가요?", "2026년 기준 부양가족 1명(본인), 월 식대 비과세 20만원일 때 월 실수령액은 약 $(Format-Num $r.Net)원입니다.")
    ,@("연봉 ${label}의 월 공제액은 얼마인가요?", "4대보험과 소득세·지방소득세를 합해 매월 약 $(Format-Num $r.Total)원이 공제됩니다.")
    ,@("연봉 ${label}에 부양가족이 4명이면 실수령액이 얼마인가요?", "본인 포함 부양가족 4명이면 소득세가 줄어 월 실수령액은 약 $(Format-Num $d[3].Net)원입니다.")
  )

  $minNote = if ($r.Gross -lt $MinMonthly) {
    "<p class=`"note`">※ 주 40시간 근무 기준 2026년 최저임금 월 환산액(209시간 × $(Format-Num $Rates.MinWageHourly)원 = $(Format-Num $MinMonthly)원)보다 낮은 금액입니다. 단시간 근무가 아니라면 근로계약을 확인해 보세요.</p>"
  } else { '' }

  $depRows = ($d | ForEach-Object -Begin { $k = 0 } -Process {
    $k++; $lbl = if ($k -eq 1) { '1명 (본인만)' } else { "${k}명" }
    "<tr><td>$lbl</td><td>$(Format-Num $_.Tax)원</td><td><strong>$(Format-Num $_.Net)원</strong></td></tr>"
  }) -join "`n            "

  $span = if ($s -ge 10000) { 2500 } else { 500 }
  $near = $Salaries | Where-Object { [math]::Abs($_ - $s) -le $span }
  $nearRows = ($near | ForEach-Object {
    $n = $all[$_]
    if ($_ -eq $s) { "<tr class=`"current`"><td>$(Format-Man $_)</td><td>$(Format-Num $n.Total)원</td><td><strong>$(Format-Num $n.Net)원</strong></td></tr>" }
    else { "<tr><td><a href=`"$_.html`">$(Format-Man $_)</a></td><td>$(Format-Num $n.Total)원</td><td>$(Format-Num $n.Net)원</td></tr>" }
  }) -join "`n            "

  $prev = if ($i -gt 0) { $p = $Salaries[$i - 1]; "<a href=`"$p.html`">← 연봉 $(Format-Man $p)</a>" } else { '<span></span>' }
  $next = if ($i -lt $Salaries.Count - 1) { $n = $Salaries[$i + 1]; "<a href=`"$n.html`">연봉 $(Format-Man $n) →</a>" } else { '<span></span>' }

  $html = (New-Head $title $desc $url '../' (New-Faq $faq)) + @"
<body>
  <header>
    <div class="container">
      <a class="logo" href="../index.html">💰 연봉 계산기</a>
      <h1>연봉 ${label} 실수령액 <span class="year-badge">2026</span></h1>
      <p class="subtitle">세전 연봉 ${label}을 받으면 매달 통장에 얼마가 들어올까요?</p>
    </div>
  </header>

  <main class="container">
    <div class="card result-card">
      <h2 class="card-title">한눈에 보기 <span class="card-sub">부양가족 1명 · 식대 비과세 월 20만원</span></h2>
      <div class="result-hero">
        <div class="result-hero-item">
          <span class="hero-label">월 실수령액</span>
          <span class="hero-amount">$(Format-Num $r.Net)원</span>
        </div>
        <div class="divider"></div>
        <div class="result-hero-item">
          <span class="hero-label">연 실수령액</span>
          <span class="hero-amount small">$(Format-Num $r.Yearly)원</span>
        </div>
      </div>
      <div class="breakdown">
        <h3>월 공제 내역 (세전 월급 $(Format-Num $r.Gross)원)</h3>
        <ul>
          <li><span class="item-label"><span class="color-dot" style="background:#6366F1"></span>국민연금 (4.75%)</span><span class="item-amount">$(Format-Num $r.Pension)원</span></li>
          <li><span class="item-label"><span class="color-dot" style="background:#F59E0B"></span>건강보험 (3.595%)</span><span class="item-amount">$(Format-Num $r.Health)원</span></li>
          <li><span class="item-label"><span class="color-dot" style="background:#10B981"></span>장기요양보험</span><span class="item-amount">$(Format-Num $r.Care)원</span></li>
          <li><span class="item-label"><span class="color-dot" style="background:#3B82F6"></span>고용보험 (0.9%)</span><span class="item-amount">$(Format-Num $r.Emp)원</span></li>
          <li><span class="item-label"><span class="color-dot" style="background:#EF4444"></span>소득세</span><span class="item-amount">$(Format-Num $r.Tax)원</span></li>
          <li><span class="item-label"><span class="color-dot" style="background:#EC4899"></span>지방소득세</span><span class="item-amount">$(Format-Num $r.Local)원</span></li>
        </ul>
        <div class="breakdown-total"><span>총 공제액</span><span>$(Format-Num $r.Total)원</span></div>
      </div>
      <a class="cta-btn" href="../index.html?salary=$($s * 10000)">내 조건(부양가족·비과세)으로 다시 계산하기</a>
    </div>

    <div class="card info-card">
      <h2>연봉 $label, 실제로는 얼마일까?</h2>
      <p>2026년 기준으로 연봉 ${label}을 받으면 세전 월급은 $(Format-Num $r.Gross)원이고, 4대보험과 세금으로 매달 약 $(Format-Num $r.Total)원이 빠져 <strong>월 $(Format-Num $r.Net)원</strong>을 받게 됩니다. 세전 금액 대비 실수령 비율은 <strong>$($r.Ratio)%</strong>입니다.</p>
      <p>공제액 가운데 가장 큰 항목은 국민연금($(Format-Num $r.Pension)원)$(if ($r.Tax -gt $r.Pension) { "보다 소득세($(Format-Num $r.Tax)원)" } else { '' })입니다. 이 연봉의 소득세 과세표준은 <strong>$($r.Bracket)% 구간</strong>에 속하며, 연봉이 100만원 오르면 월 실수령액은 약 $(Format-Num $raiseGain)원 늘어납니다.</p>
      <p>세전 월급을 주 40시간(월 209시간) 근무로 나누면 시급은 약 $(Format-Num $hourly)원입니다.</p>
      $minNote

      <h3>부양가족 수별 월 실수령액</h3>
      <div class="table-wrap">
        <table class="info-table">
          <thead><tr><th>부양가족 (본인 포함)</th><th>월 소득세</th><th>월 실수령액</th></tr></thead>
          <tbody>
            $depRows
          </tbody>
        </table>
      </div>

      <h3>비슷한 연봉 실수령액 비교</h3>
      <div class="table-wrap">
        <table class="info-table">
          <thead><tr><th>연봉</th><th>월 공제액</th><th>월 실수령액</th></tr></thead>
          <tbody>
            $nearRows
          </tbody>
        </table>
      </div>
      <p class="more-link"><a href="../salary-table.html">2026년 연봉 실수령액표 전체 보기 →</a></p>

      <h3>자주 묻는 질문</h3>
      <div class="faq-list">
$(($faq | ForEach-Object { "        <div class=`"faq-item`"><div class=`"faq-q`">Q. $($_[0])</div><div class=`"faq-a`">$($_[1])</div></div>" }) -join "`n")
      </div>

      <nav class="pager">$prev$next</nav>
    </div>
  </main>

"@ + (New-Foot '../')
  Save-Page "salary/$s.html" $html
}

# ===== 연봉 실수령액표 (허브) =====
$rows = ($Salaries | ForEach-Object {
  $n = $all[$_]
  "<tr><td><a href=`"salary/$_.html`">$(Format-Man $_)</a></td><td>$(Format-Num $n.Gross)원</td><td>$(Format-Num ($n.Pension + $n.Health + $n.Care + $n.Emp))원</td><td>$(Format-Num ($n.Tax + $n.Local))원</td><td><strong>$(Format-Num $n.Net)원</strong></td></tr>"
}) -join "`n            "
$r3 = $all[3000]; $r5 = $all[5000]; $r1 = $all[10000]
$tfaq = @(
  ,@("연봉 3,000만원 월 실수령액은 얼마인가요?", "2026년 기준 부양가족 1명, 식대 비과세 월 20만원일 때 약 $(Format-Num $r3.Net)원입니다.")
  ,@("연봉 5,000만원 월 실수령액은 얼마인가요?", "2026년 기준 부양가족 1명, 식대 비과세 월 20만원일 때 약 $(Format-Num $r5.Net)원입니다.")
  ,@("연봉 1억원 월 실수령액은 얼마인가요?", "2026년 기준 부양가족 1명, 식대 비과세 월 20만원일 때 약 $(Format-Num $r1.Net)원입니다.")
)
$table = (New-Head '2026 연봉 실수령액표 — 연봉 2천만원부터 1억5천만원까지 세후 월급 한눈에' "2026년 연봉 실수령액표. 연봉 2,000만원부터 1억 5,000만원까지 4대보험과 소득세를 뺀 월 실수령액을 한 표로 정리했습니다. 연봉 3천 월 $(Format-Num $r3.Net)원, 5천 월 $(Format-Num $r5.Net)원." "$Base/salary-table.html" '' (New-Faq $tfaq)) + @"
<body>
  <header>
    <div class="container">
      <a class="logo" href="index.html">💰 연봉 계산기</a>
      <h1>2026 연봉 실수령액표 <span class="year-badge">2026</span></h1>
      <p class="subtitle">연봉 2천만원부터 1억 5천만원까지, 세후 월급을 한 표로 확인하세요</p>
    </div>
  </header>

  <main class="container">
    <div class="card info-card">
      <h2>표 보는 법</h2>
      <p>2026년 4대보험 요율(국민연금 4.75%, 건강보험 3.595%, 장기요양 건강보험료의 13.14%, 고용보험 0.9%)과 소득세를 반영했습니다. 부양가족 1명(본인), 월 식대 비과세 20만원 기준이며, 연봉을 누르면 공제 내역과 부양가족별 실수령액을 자세히 볼 수 있습니다.</p>
      <a class="cta-btn" href="index.html">내 조건으로 직접 계산하기</a>
      <div class="table-wrap">
        <table class="info-table salary-table">
          <thead><tr><th>연봉</th><th>세전 월급</th><th>4대보험</th><th>소득세·지방세</th><th>월 실수령액</th></tr></thead>
          <tbody>
            $rows
          </tbody>
        </table>
      </div>
      <p class="note">최종 업데이트: $Today · 실제 급여는 회사의 원천징수 방식(간이세액표 80·100·120% 선택)과 개인 공제 항목에 따라 차이가 있을 수 있습니다.</p>
    </div>
  </main>

"@ + (New-Foot '')
Save-Page 'salary-table.html' $table

# ===== sitemap.xml =====
$urls = @("$Base/|1.0", "$Base/salary-table.html|0.9") + ($Salaries | ForEach-Object { "$Base/salary/$_.html|0.7" }) +
        @("$Base/about.html|0.3", "$Base/privacy.html|0.3", "$Base/contact.html|0.3")
$sm = "<?xml version=`"1.0`" encoding=`"UTF-8`"?>`n<urlset xmlns=`"http://www.sitemaps.org/schemas/sitemap/0.9`">`n" +
      (($urls | ForEach-Object { $u, $p = $_ -split '\|'; "  <url>`n    <loc>$u</loc>`n    <lastmod>$Today</lastmod>`n    <priority>$p</priority>`n  </url>" }) -join "`n") +
      "`n</urlset>`n"
Save-Page 'sitemap.xml' $sm

"generated $($Salaries.Count) salary pages + salary-table.html + sitemap.xml"
"check: 3000=$(Format-Num $all[3000].Net)  5000=$(Format-Num $all[5000].Net)  10000=$(Format-Num $all[10000].Net)"
