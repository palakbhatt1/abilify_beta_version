param(
  [Parameter(Mandatory=$true)] [string]$CsvPath,
  [Parameter(Mandatory=$true)] [string]$SupabaseUrl,
  [Parameter(Mandatory=$true)] [string]$ServiceRole,
  [switch]$CreateTherapists,
  [string]$DefaultCity = 'Delhi',
  [int]$DefaultPrice = 1200
)

# CSV columns: phone,password,full_name,role,city,languages,experience_years,rating,price_per_session
# Example row:
# +91XXXXXXXXXX,StrongPass!234,Beta Tester 1,therapist,Delhi,"English|Hindi",5,4.9,1200

if (!(Test-Path $CsvPath)) { throw "CSV not found: $CsvPath" }

$headers = @{ apikey = $ServiceRole; Authorization = "Bearer $ServiceRole"; 'Content-Type'='application/json'; 'Accept'='application/json' }
$restHeaders = $headers + @{ Prefer = 'return=representation,resolution=merge-duplicates' }

# Preflight: verify Service Role works (should not return 401/403)
try {
  $null = Invoke-RestMethod -Method Get -Uri "$SupabaseUrl/auth/v1/admin/users?per_page=1&page=1" -Headers $headers
} catch {
  throw "Service Role check failed: ensure you're using the Service Role key (not anon). $_"
}

$rows = Import-Csv $CsvPath
foreach ($r in $rows) {
  $phone = $r.phone.Trim()
  $pwd = $r.password
  $fullName = if ($r.full_name) { $r.full_name } else { 'Beta User' }
  $role = if ($r.role) { $r.role } else { 'parent' }

  Write-Host "Creating user $phone ($role) ..."
  $body = @{ phone=$phone; password=$pwd; phone_confirm=$true; user_metadata=@{ full_name=$fullName } } | ConvertTo-Json
  try {
    $res = Invoke-RestMethod -Method Post -Uri "$SupabaseUrl/auth/v1/admin/users" -Headers $headers -Body $body
    $uid = $res.user.id
  } catch {
    Write-Warning "Create user failed (may already exist): $_"
    # Try to fetch existing user id (encode '+' correctly)
    try {
      $encPhone = [System.Web.HttpUtility]::UrlEncode($phone)
      $users = Invoke-RestMethod -Uri "$SupabaseUrl/auth/v1/admin/users?phone=$encPhone" -Headers $headers -Method Get
      if ($users -and $users.users -and $users.users.Count -gt 0) {
        $uid = $users.users[0].id
      } else {
        # Fallback: list a page and match by phone locally
        $list = Invoke-RestMethod -Uri "$SupabaseUrl/auth/v1/admin/users?per_page=200&page=1" -Headers $headers -Method Get
        if ($list -and $list.users) {
          $match = $list.users | Where-Object { $_.phone -eq $phone }
          if ($match) { $uid = $match[0].id }
        }
      }
      if (-not $uid) { throw "User not found by phone $phone" }
    } catch { throw "Could not get user id for $phone" }
  }

  # Upsert profile
  if (-not $uid) { throw "User id missing for $phone; cannot upsert profile" }
  $profile = @{ id=$uid; role=$role; full_name=$fullName } | ConvertTo-Json
  try {
    Invoke-RestMethod -Method Post -Uri "$SupabaseUrl/rest/v1/profiles?on_conflict=id" -Headers $restHeaders -Body "[$profile]" | Out-Null
    # Verify it exists now
    $check = Invoke-RestMethod -Method Get -Uri "$SupabaseUrl/rest/v1/profiles?id=eq.$uid" -Headers $headers
    if (-not $check -or $check.Count -eq 0) {
      Write-Warning "Profile row not found after upsert; retrying once..."
      Invoke-RestMethod -Method Post -Uri "$SupabaseUrl/rest/v1/profiles?on_conflict=id" -Headers $restHeaders -Body "[$profile]" | Out-Null
      $check2 = Invoke-RestMethod -Method Get -Uri "$SupabaseUrl/rest/v1/profiles?id=eq.$uid" -Headers $headers
      if (-not $check2 -or $check2.Count -eq 0) {
        throw "Profile still missing for $phone (id=$uid) after retry"
      }
    }
  } catch [System.Net.WebException] {
    $resp = $_.Exception.Response; $raw = $null; if ($resp) { $sr = New-Object System.IO.StreamReader($resp.GetResponseStream()); $raw = $sr.ReadToEnd() }
    throw ("Profiles upsert failed for {0}: {1}" -f $phone, $raw)
  }

  $shouldTherapist = $CreateTherapists.IsPresent -or ($role -eq 'therapist')
  if ($shouldTherapist) {
    $city = if ($r.city) { $r.city } else { $DefaultCity }
    $langs = @()
    if ($r.languages) { $langs = $r.languages -split '\|' }
    $exp = if ($r.experience_years) { [int]$r.experience_years } else { 5 }
    $rating = if ($r.rating) { [double]$r.rating } else { 4.8 }
    $price = if ($r.price_per_session) { [int]$r.price_per_session } else { $DefaultPrice }

    $ther = @{ id=$uid; name=$fullName; city=$city; languages=$langs; availability='both'; experience_years=$exp; rating=$rating; price_per_session=$price } | ConvertTo-Json
    try {
      Invoke-RestMethod -Method Post -Uri "$SupabaseUrl/rest/v1/therapists?on_conflict=id" -Headers $restHeaders -Body "[$ther]" | Out-Null
      # Verify exists
      $tcheck = Invoke-RestMethod -Method Get -Uri "$SupabaseUrl/rest/v1/therapists?id=eq.$uid" -Headers $headers
      if (-not $tcheck -or $tcheck.Count -eq 0) {
        Write-Warning "Therapist row not found after upsert for $phone (id=$uid)."
      }
    } catch [System.Net.WebException] {
      $resp = $_.Exception.Response; $raw = $null; if ($resp) { $sr = New-Object System.IO.StreamReader($resp.GetResponseStream()); $raw = $sr.ReadToEnd() }
      throw ("Therapists upsert failed for {0}: {1}" -f $phone, $raw)
    }
  }

  Write-Host "[OK] Done $phone"
}
