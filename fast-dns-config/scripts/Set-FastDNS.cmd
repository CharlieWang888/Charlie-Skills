@echo off
setlocal EnableDelayedExpansion
title 公共 DNS 自动测速与配置
color 0B

REM ============================================================
REM  用法:
REM    Set-FastDNS.cmd          完整流程: 测速 + 配置 （需管理员）
REM    Set-FastDNS.cmd /test    仅测速显示结果，不修改 DNS
REM
REM  逻辑 （v2 全区域混排）:
REM    0. 权限检查 + VPN 虚拟网卡检测（开着 VPN 测速会失真）
REM    1. 先 ping baidu + sina, 两者都不通则判定断网, 直接放弃
REM    2. 写入前 flushdns, 清掉旧缓存
REM    3. 混排测速全部候选 （中国大陆 / 港澳台 / 亚洲 / 美国 / 欧洲）
REM    4. 取延迟最快的前 6 个写入网卡, 写入后再次 flushdns
REM
REM  候选池来源: 云厂商/大厂 DNS 均有一手官方来源；运营商"全国通用"
REM    地址来自第三方汇编、仅供实测参考；华为云/京东云只有权威 DNS
REM    （非递归），故未纳入。
REM  部分运营商及公共 DNS 地址参考自 Kukaina/DnsTools 项目:
REM    https://github.com/Kukaina/DnsTools/
REM
REM  注意: 全区域混排时, 国内节点延迟天然低, 前 6 名通常是国内 DNS,
REM    国外节点很难入选。这是"混排"策略的预期表现, 非故障。
REM ============================================================

REM 网卡自动检测: 若已通过环境变量 IFACE 指定则沿用, 否则取第一个已连接且非虚拟的网卡。
if defined IFACE goto :iface_ready
for /f "skip=3 tokens=2,4*" %%a in ('netsh interface show interface 2^>nul') do (
  if not defined IFACE (
    echo %%a | findstr /c:/已连接/ >nul
    if not errorlevel 1 (
      echo %%b | findstr /i "TAP TUN VPN WireGuard Clash WGL Mihomo v2ray Tailscale VMware" >nul
      if errorlevel 1 set "IFACE=%%b"
    )
  )
)
:iface_ready
if not defined IFACE (
  echo [X] 未找到已连接的物理网卡, 请手动设置: set IFACE=你的网卡名
  pause
  exit /b 1
)
set "Q=www.baidu.com"
set "S=www.sina.com.cn"
set "TMP_ALL=%temp%\fastdns_all.txt"
set "TESTMODE=0"
if /i "%~1"=="/test" set "TESTMODE=1"

echo ============================================================
echo     公共 DNS 自动测速 + 配置  （全区域混排, 取最快 6 个）
echo ============================================================
echo   目标网卡 : %IFACE%
if "%TESTMODE%"=="1" (echo   运行模式 : 测试模式, 不修改 DNS) else (echo   运行模式 : 完整配置)
echo.

REM ---- 非测试模式需要管理员权限 ----
if not "%TESTMODE%"=="1" (
  net session >nul 2>&1
  if !errorlevel! neq 0 (
    echo [!] 修改 DNS 需要管理员权限, 正在请求提权...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
  )
)

REM ---- VPN / 虚拟网卡检测 ----
REM 开着 VPN 时: ping 走隧道导致测速失真, 且写入的 DNS 可能被 VPN 接管。
REM 只检测真正在运行（Up）的网卡, 忽略已断开的 TAP/TUN 残留, 避免误报。
set "VPN_FOUND="
REM 解析 netsh: tokens=2=状态（已连接/已断开连接）, tokens=3*=网卡名。
REM 只认状态为"已连接"且名称含 VPN 关键词的网卡, 忽略断开的 TAP 残留。
for /f "skip=3 tokens=2,3*" %%a in ('netsh interface show interface 2^>nul') do (
  if not defined VPN_FOUND (
    echo %%a | findstr /c:"已连接" >nul
    if not errorlevel 1 (
      echo %%b | findstr /i "TAP TUN VPN WireGuard Clash WGL Mihomo v2ray Tailscale" >nul
      if not errorlevel 1 set "VPN_FOUND=%%b"
    )
  )
)
if defined VPN_FOUND (
  echo.
  echo   [!] 检测到疑似 VPN / 虚拟网卡 （TAP/TUN/WireGuard/Clash 等）。
  echo       开着 VPN 时 ping 测速会走隧道而失真, 写入的 DNS 也可能被接管。
  echo       强烈建议先完全退出 VPN, 再重新运行本脚本。
  echo.
  set "CONT="
  set /p "CONT=  仍要继续? 输入 y 继续, 直接回车退出: "
  if /i not "!CONT!"=="y" (
    echo   已取消。请关闭 VPN 后重试。
    exit /b 1
  )
)

REM ---- 写入前: 清除本机 DNS 缓存 ----
if not "%TESTMODE%"=="1" (
  echo [*] 清除旧 DNS 缓存 （写入前） ...
  ipconfig /flushdns >nul 2>&1
)

REM ---- [1/4] 断网检测 ----
echo.
echo [1/4] 检测网络连通性...
ping -n 2 -w 2000 %Q% | findstr /i "TTL=" >nul && (set "n1=1") || (set "n1=0")
ping -n 2 -w 2000 %S% | findstr /i "TTL=" >nul && (set "n2=1") || (set "n2=0")
if "!n1!"=="0" if "!n2!"=="0" (
  echo.
  echo   [X] %Q% 与 %S% 均无法连通 —— 判定为断网, 放弃修改 DNS。
  echo       按规则: 两者都不通才判定断网, 当前均已超时。
  pause
  exit /b 1
)
echo   [OK] 网络连通 （baidu=!n1!  sina=!n2!）, 继续测速。

REM ---- [2/4] 全区域混排测速 ----
echo.
echo [2/4] 测速 - 全区域公共 DNS 混排 ...
echo       候选约 150 个, 逐个 ping 3 次, 全部测完需 1-3 分钟, 请稍候。
del "!TMP_ALL!" 2>nul

REM --- 中国大陆: 云厂商 / 大型互联网公司 （官方来源） ---
call :measure 223.5.5.5        AliDNS      "!TMP_ALL!"
call :measure 223.6.6.6        AliDNS      "!TMP_ALL!"
call :measure 119.29.29.29     DNSPod      "!TMP_ALL!"
call :measure 182.254.116.116  DNSPod      "!TMP_ALL!"
call :measure 180.76.76.76     BaiduDNS    "!TMP_ALL!"
call :measure 180.184.1.1      Volcengine  "!TMP_ALL!"
call :measure 180.184.2.2      Volcengine  "!TMP_ALL!"
call :measure 59.49.8.8        CTYunDNS    "!TMP_ALL!"
call :measure 60.188.100.188   CTYunDNS    "!TMP_ALL!"
call :measure 211.136.17.107   MobileCloud "!TMP_ALL!"
call :measure 211.136.20.203   MobileCloud "!TMP_ALL!"

REM --- 中国大陆: 通用 / 教育网 / 传统公共 DNS ---
call :measure 114.114.114.114  114DNS      "!TMP_ALL!"
call :measure 114.114.115.115  114DNS      "!TMP_ALL!"
call :measure 1.2.4.8           CNNIC      "!TMP_ALL!"
call :measure 210.2.4.8         CNNIC      "!TMP_ALL!"
call :measure 101.226.4.6       360DNS      "!TMP_ALL!"
call :measure 218.30.118.6      360DNS      "!TMP_ALL!"
call :measure 101.6.6.6         TUNA        "!TMP_ALL!"

REM --- 中国大陆: 运营商"全国通用" （第三方汇编, 仅供参考, 靠实测淘汰） ---
call :measure 218.2.2.2         Telecom     "!TMP_ALL!"
call :measure 218.4.4.4         Telecom     "!TMP_ALL!"
call :measure 123.123.123.123   Unicom      "!TMP_ALL!"
call :measure 123.123.123.124   Unicom      "!TMP_ALL!"
call :measure 211.138.180.2     Mobile      "!TMP_ALL!"
call :measure 211.138.180.3     Mobile      "!TMP_ALL!"


REM --- 中国大陆: 其他公共 DNS （oneDNS / DNS派联通 / V2EX） ---
call :measure 117.50.11.11    oneDNS      "!TMP_ALL!"
call :measure 117.50.22.22    oneDNS      "!TMP_ALL!"
call :measure 123.125.81.6    DNS-CU      "!TMP_ALL!"
call :measure 140.207.198.6   DNS-CU      "!TMP_ALL!"
call :measure 199.91.73.222   V2EX        "!TMP_ALL!"
call :measure 178.79.131.110  V2EX        "!TMP_ALL!"

REM --- 中国大陆: 分省电信 DNS （50个, 地域性强/跨省易绕路, 靠实测淘汰） ---
call :measure 61.132.163.68   AH-CT       "!TMP_ALL!"
call :measure 202.102.213.68  AH-CT       "!TMP_ALL!"
call :measure 219.141.136.10  BJ-CT       "!TMP_ALL!"
call :measure 219.141.140.10  BJ-CT       "!TMP_ALL!"
call :measure 61.128.192.68   CQ-CT       "!TMP_ALL!"
call :measure 61.128.128.68   CQ-CT       "!TMP_ALL!"
call :measure 218.85.152.99   FJ-CT       "!TMP_ALL!"
call :measure 218.85.157.99   FJ-CT       "!TMP_ALL!"
call :measure 202.100.64.68   GS-CT       "!TMP_ALL!"
call :measure 61.178.0.93     GS-CT       "!TMP_ALL!"
call :measure 202.96.128.86   GD-CT       "!TMP_ALL!"
call :measure 202.96.128.166  GD-CT       "!TMP_ALL!"
call :measure 202.96.134.33   GD-CT       "!TMP_ALL!"
call :measure 202.96.128.68   GD-CT       "!TMP_ALL!"
call :measure 202.103.225.68  GX-CT       "!TMP_ALL!"
call :measure 202.103.224.68  GX-CT       "!TMP_ALL!"
call :measure 202.98.192.67   GZ-CT       "!TMP_ALL!"
call :measure 202.98.198.167  GZ-CT       "!TMP_ALL!"
call :measure 222.88.88.88    HN-CT       "!TMP_ALL!"
call :measure 222.85.85.85    HN-CT       "!TMP_ALL!"
call :measure 219.147.198.230 HLJ-CT      "!TMP_ALL!"
call :measure 219.147.198.242 HLJ-CT      "!TMP_ALL!"
call :measure 202.103.24.68   HB-CT       "!TMP_ALL!"
call :measure 202.103.0.68    HB-CT       "!TMP_ALL!"
call :measure 222.246.129.80  HO-CT       "!TMP_ALL!"
call :measure 59.51.78.211    HO-CT       "!TMP_ALL!"
call :measure 61.147.37.1     JS-CT       "!TMP_ALL!"
call :measure 218.2.135.1     JS-CT       "!TMP_ALL!"
call :measure 202.101.224.69  JX-CT       "!TMP_ALL!"
call :measure 202.101.226.68  JX-CT       "!TMP_ALL!"
call :measure 219.148.162.31  NM-CT       "!TMP_ALL!"
call :measure 222.74.39.50    NM-CT       "!TMP_ALL!"
call :measure 219.146.1.66    SD-CT       "!TMP_ALL!"
call :measure 219.147.1.66    SD-CT       "!TMP_ALL!"
call :measure 218.30.19.40    SN-CT       "!TMP_ALL!"
call :measure 61.134.1.4      SN-CT       "!TMP_ALL!"
call :measure 202.96.209.133  SH-CT       "!TMP_ALL!"
call :measure 116.228.111.118 SH-CT       "!TMP_ALL!"
call :measure 202.96.209.5    SH-CT       "!TMP_ALL!"
call :measure 108.168.255.118 SH-CT       "!TMP_ALL!"
call :measure 61.139.2.69     SC-CT       "!TMP_ALL!"
call :measure 218.6.200.139   SC-CT       "!TMP_ALL!"
call :measure 219.150.32.132  TJ-CT       "!TMP_ALL!"
call :measure 219.146.0.132   TJ-CT       "!TMP_ALL!"
call :measure 222.172.200.68  YN-CT       "!TMP_ALL!"
call :measure 61.166.150.123  YN-CT       "!TMP_ALL!"
call :measure 202.101.172.35  ZJ-CT       "!TMP_ALL!"
call :measure 61.153.177.196  ZJ-CT       "!TMP_ALL!"
call :measure 61.153.81.75    ZJ-CT       "!TMP_ALL!"
call :measure 60.191.244.5    ZJ-CT       "!TMP_ALL!"

REM --- 中国大陆: 分省联通 DNS （35个, 地域性强/跨省易绕路, 靠实测淘汰） ---
call :measure 202.106.0.20    BJ-CU       "!TMP_ALL!"
call :measure 202.106.195.68  BJ-CU       "!TMP_ALL!"
call :measure 221.5.203.98    CQ-CU       "!TMP_ALL!"
call :measure 221.7.92.98     CQ-CU       "!TMP_ALL!"
call :measure 210.21.196.6    GD-CU       "!TMP_ALL!"
call :measure 221.5.88.88     GD-CU       "!TMP_ALL!"
call :measure 202.99.160.68   HEB-CU      "!TMP_ALL!"
call :measure 202.99.166.4    HEB-CU      "!TMP_ALL!"
call :measure 202.102.224.68  HN-CU       "!TMP_ALL!"
call :measure 202.102.227.68  HN-CU       "!TMP_ALL!"
call :measure 202.97.224.69   HLJ-CU      "!TMP_ALL!"
call :measure 202.97.224.68   HLJ-CU      "!TMP_ALL!"
call :measure 202.98.0.68     JL-CU       "!TMP_ALL!"
call :measure 202.98.5.68     JL-CU       "!TMP_ALL!"
call :measure 221.6.4.66      JS-CU       "!TMP_ALL!"
call :measure 221.6.4.67      JS-CU       "!TMP_ALL!"
call :measure 202.99.224.68   NM-CU       "!TMP_ALL!"
call :measure 202.99.224.8    NM-CU       "!TMP_ALL!"
call :measure 202.102.128.68  SD-CU       "!TMP_ALL!"
call :measure 202.102.152.3   SD-CU       "!TMP_ALL!"
call :measure 202.102.134.68  SD-CU       "!TMP_ALL!"
call :measure 202.102.154.3   SD-CU       "!TMP_ALL!"
call :measure 202.99.192.66   SX-CU       "!TMP_ALL!"
call :measure 202.99.192.68   SX-CU       "!TMP_ALL!"
call :measure 221.11.1.67     SN-CU       "!TMP_ALL!"
call :measure 221.11.1.68     SN-CU       "!TMP_ALL!"
call :measure 210.22.70.3     SH-CU       "!TMP_ALL!"
call :measure 119.6.6.6       SC-CU       "!TMP_ALL!"
call :measure 124.161.87.155  SC-CU       "!TMP_ALL!"
call :measure 202.99.104.68   TJ-CU       "!TMP_ALL!"
call :measure 202.99.96.68    TJ-CU       "!TMP_ALL!"
call :measure 221.12.1.227    ZJ-CU       "!TMP_ALL!"
call :measure 221.12.33.227   ZJ-CU       "!TMP_ALL!"
call :measure 202.96.69.38    LN-CU       "!TMP_ALL!"
call :measure 202.96.64.68    LN-CU       "!TMP_ALL!"

REM --- 中国大陆: 分省移动 DNS （8个, 地域性强/跨省易绕路, 靠实测淘汰） ---
call :measure 221.131.143.69  JS-CM       "!TMP_ALL!"
call :measure 112.4.0.55      JS-CM       "!TMP_ALL!"
call :measure 218.201.96.130  SD-CM       "!TMP_ALL!"
call :measure 211.137.191.26  SD-CM       "!TMP_ALL!"
call :measure 221.179.38.7    GD-CM       "!TMP_ALL!"
call :measure 120.196.165.7   GD-CM       "!TMP_ALL!"
call :measure 211.136.192.6   GD-CM       "!TMP_ALL!"
call :measure 120.196.165.24  GD-CM       "!TMP_ALL!"

REM --- 中国香港 / 中国台湾 ---
call :measure 101.101.101.101   Quad101-TW  "!TMP_ALL!"
call :measure 168.95.1.1        HiNet-TW    "!TMP_ALL!"
call :measure 203.80.96.10      HKBN-HK     "!TMP_ALL!"
call :measure 218.102.23.228    PCCW-HK     "!TMP_ALL!"

REM --- 亚洲其他 （韩国 / 日本） ---
call :measure 168.126.63.1      KT-KR       "!TMP_ALL!"
call :measure 168.126.63.2      KT-KR       "!TMP_ALL!"
call :measure 203.181.14.1      IIJ-JP      "!TMP_ALL!"
call :measure 203.181.14.2      IIJ-JP      "!TMP_ALL!"

REM --- 美国 ---
call :measure 8.8.8.8           Google      "!TMP_ALL!"
call :measure 8.8.4.4           Google      "!TMP_ALL!"
call :measure 1.1.1.1           Cloudflare  "!TMP_ALL!"
call :measure 1.0.0.1           Cloudflare  "!TMP_ALL!"
call :measure 208.67.222.222    OpenDNS     "!TMP_ALL!"
call :measure 208.67.220.220    OpenDNS     "!TMP_ALL!"
call :measure 4.2.2.1           Level3      "!TMP_ALL!"
call :measure 4.2.2.2           Level3      "!TMP_ALL!"
call :measure 156.154.70.1      Neustar     "!TMP_ALL!"
call :measure 64.6.64.6         Verisign    "!TMP_ALL!"

REM --- 欧洲 ---
call :measure 9.9.9.9           Quad9       "!TMP_ALL!"
call :measure 149.112.112.112   Quad9       "!TMP_ALL!"
call :measure 94.140.14.14      AdGuard     "!TMP_ALL!"
call :measure 94.140.15.15      AdGuard     "!TMP_ALL!"
call :measure 84.200.69.80      DNS.WATCH   "!TMP_ALL!"
call :measure 84.200.70.40      DNS.WATCH   "!TMP_ALL!"
call :measure 185.222.222.222   DNS.SB      "!TMP_ALL!"

REM ---- [3/4] 选出最快的 6 个 （全区域混排） ----
echo.
echo [3/4] 测速结果排序 （全区域混排）:
echo.
echo   --- 延迟最快的前 6 ---
set /a i=0
for /f "tokens=1,2,3,4" %%a in ('sort "!TMP_ALL!"') do (
  if !i! lss 6 if not "%%a"=="9999" (
    set /a i+=1
    set "D!i!=%%b"
    echo     !i!. %%b  %%c  [%%d ms]
  )
)
if !i!==0 echo     （无可用 DNS）
set /a total=i
echo.
echo   共选出 !total! 个 DNS。

REM ---- 测试模式到此结束 ----
if "%TESTMODE%"=="1" (
  echo.
  echo [测试模式] 未修改任何 DNS。去掉 /test 参数运行即可应用以上配置。
  pause
  exit /b 0
)

if !total!==0 (
  echo   [X] 没有可用 DNS, 放弃配置。
  pause
  exit /b 1
)

REM ---- [4/4] 写入 DNS ----
echo.
echo [4/4] 正在写入 DNS 到网卡 "%IFACE%" ...
netsh interface ipv4 set dns name="%IFACE%" source=static address=!D1! primary >nul
if defined D2 netsh interface ipv4 add dns name="%IFACE%" address=!D2! index=2 >nul
if defined D3 netsh interface ipv4 add dns name="%IFACE%" address=!D3! index=3 >nul
if defined D4 netsh interface ipv4 add dns name="%IFACE%" address=!D4! index=4 >nul
if defined D5 netsh interface ipv4 add dns name="%IFACE%" address=!D5! index=5 >nul
if defined D6 netsh interface ipv4 add dns name="%IFACE%" address=!D6! index=6 >nul

REM ---- 写入后: 再次清除缓存, 让新 DNS 立即生效 ----
echo.
echo [*] 清除 DNS 缓存 （写入后）, 使新配置立即生效 ...
ipconfig /flushdns >nul 2>&1

echo.
echo   写入完成, 当前 DNS 配置:
echo.
netsh interface ipv4 show dns name="%IFACE%"

REM ---- 验证 ----
echo 正在验证解析...
ping -n 2 -w 2000 %Q% | findstr /i "TTL=" >nul && (echo   [OK] %Q% 解析正常) || (echo   [!] %Q% 无法解析, 请检查)
ping -n 2 -w 2000 %S% | findstr /i "TTL=" >nul && (echo   [OK] %S% 解析正常) || (echo   [!] %S% 无法解析, 请检查)

echo.
echo 完成。如需回退到路由器自动分配, 运行:
echo   netsh interface ipv4 set dns name="%IFACE%" source=dhcp
echo.
pause
endlocal
exit /b 0


REM ============================================================
REM  子程序: 测量单个 DNS 的 ping 平均延迟
REM  %1=IP  %2=名称  %3=目标临时文件
REM  跨语言: 取 ping 输出中 "含 ms 且不含 TTL" 的统计行,
REM          该行最后一个 token 即平均延迟（如 24ms）。
REM ============================================================
:measure
set "avg=9999"
set "line="
for /f "tokens=*" %%l in ('ping -n 3 -w 1000 %1 ^| findstr "ms" ^| findstr /v "TTL"') do set "line=%%l"
if defined line (
  for %%n in (!line!) do set "last=%%n"
  set "t=!last:ms=!"
  set "t=!t:,=!"
  echo !t!| findstr /r "^[0-9][0-9]*$" >nul && set "avg=!t!"
)
set "padded=000!avg!"
set "padded=!padded:~-4!"
echo !padded! %1 %2 !avg!>>"%~3"
echo     !avg! ms  ^<-  %1  %2
goto :eof
