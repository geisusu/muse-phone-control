# pc_agent.ps1 - Windows desktop agent (interactive session only)
# Listens on 127.0.0.1, token auth, user32 P/Invoke for mouse/keyboard.
# Run at logon via Task Scheduler. Token from env PC_AGENT_TOKEN.
param([int]$Port = 18711)
$ErrorActionPreference = "Stop"
Add-Type @"
using System; using System.Runtime.InteropServices;
public class U32 {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, IntPtr e);
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint f, IntPtr e);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int n);
}
"@
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$TOKEN = $env:PC_AGENT_TOKEN
$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add("http://127.0.0.1:$Port/")
$listener.Start()
Write-Host "pc_agent listening on 127.0.0.1:$Port"
function ClickAt($x, $y, $btn) {
  [U32]::SetCursorPos($x, $y) | Out-Null; Start-Sleep -Milliseconds 60
  $down = if ($btn -eq "right") { 0x0008 } else { 0x0002 }
  $up   = if ($btn -eq "right") { 0x0010 } else { 0x0004 }
  [U32]::mouse_event($down, 0, 0, 0, [IntPtr]::Zero); [U32]::mouse_event($up, 0, 0, 0, [IntPtr]::Zero)
}
while ($listener.IsListening) {
  $ctx = $listener.GetContext(); $req = $ctx.Request; $res = $ctx.Response
  try {
    if ($TOKEN -and $req.Headers["Authorization"] -ne "Bearer $TOKEN") { $res.StatusCode = 401; $res.Close(); continue }
    $reader = [System.IO.StreamReader]::new($req.InputStream)
    $body = $reader.ReadToEnd() | ConvertFrom-Json
    $out = @{ ok = $true }
    switch ($body.action) {
      "move"  { [U32]::SetCursorPos($body.x, $body.y) | Out-Null }
      "click" { ClickAt $body.x $body.y "left" }
      "double" { ClickAt $body.x $body.y "left"; Start-Sleep -Milliseconds 80; ClickAt $body.x $body.y "left" }
      "right" { ClickAt $body.x $body.y "right" }
      "drag"  { [U32]::SetCursorPos($body.x1, $body.y1) | Out-Null; [U32]::mouse_event(0x0002,0,0,0,[IntPtr]::Zero); Start-Sleep -Milliseconds 80; [U32]::SetCursorPos($body.x2, $body.y2) | Out-Null; [U32]::mouse_event(0x0004,0,0,0,[IntPtr]::Zero) }
      "scroll" { [U32]::mouse_event(0x0800, 0, 0, [uint32]([int]$body.delta), [IntPtr]::Zero) }
      "type"  { Set-Clipboard -Value $body.text; Start-Sleep -Milliseconds 60; [System.Windows.Forms.SendKeys]::SendWait("^v") }
      "key"   { [System.Windows.Forms.SendKeys]::SendWait($body.keys) }
      "foreground" { $sb = [System.Text.StringBuilder]::new(512); [U32]::GetWindowText([U32]::GetForegroundWindow(), $sb, 512) | Out-Null; $out.title = $sb.ToString() }
      "screenshot" {
        $scr = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $bmp = [System.Drawing.Bitmap]::new($scr.Width, $scr.Height)
        $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($scr.Location, [System.Drawing.Point]::Empty, $scr.Size)
        $ms = [System.IO.MemoryStream]::new(); $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
        $out.png_b64 = [Convert]::ToBase64String($ms.ToArray())
      }
      default { $out = @{ ok = $false; error = "action not whitelisted" } }
    }
    $json = $out | ConvertTo-Json -Compress
  } catch { $json = (@{ ok = $false; error = $_.Exception.Message } | ConvertTo-Json -Compress) }
  $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
  $res.ContentType = "application/json"; $res.OutputStream.Write($bytes, 0, $bytes.Length); $res.Close()
}
