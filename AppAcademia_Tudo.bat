@echo off
setlocal enabledelayedexpansion
title Hub Apps - Menu Unico
color 0B

set "APP_ROOT=C:\App_Academia"
set "BACKEND_REPO_DIR=%APP_ROOT%\AppAcademia"
set "BACKEND_DIR=%BACKEND_REPO_DIR%"
if not exist "%BACKEND_DIR%\pom.xml" if exist "%BACKEND_REPO_DIR%\bin\pom.xml" set "BACKEND_DIR=%BACKEND_REPO_DIR%\bin"
if not exist "%BACKEND_DIR%\pom.xml" if exist "%APP_ROOT%\bin\pom.xml" set "BACKEND_DIR=%APP_ROOT%\bin"
set "BACKEND_JAR="
set "FLUTTER_DIR=%APP_ROOT%\task_manager_flutter"
set "FLUTTER_CLIENT_DIR=%APP_ROOT%\task_manager_flutter"
set "FLUTTER_BASE_DIR=%APP_ROOT%\task_manager_flutter_merged_final"
set "FLUTTER_POR_CLIENTE_DIR=%APP_ROOT%\task_manager_flutter_por_cliente"
set "FLUTTER_EMITAI_DIR=%APP_ROOT%\task_manager_flutter_emitai"
set "FLUTTER_V003_DIR=%APP_ROOT%\task_manager_AppAcademiaV003"
set "FLUTTER_DANIEL_DIR=%APP_ROOT%\task_manager_appDaniel"
set "FLUTTER_ADMIN_DIR=%APP_ROOT%\task_manager_admin_panel"
set "SELENIUM_DIR=%APP_ROOT%\.selenium-app-academia-e2e"
set "DESKTOP=%USERPROFILE%\Desktop"
set "ADB=%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
if not exist "%ADB%" set "ADB=C:\Program Files\BlueStacks_nxt\HD-Adb.exe"
set "JAVA_HOME=C:\Program Files\Java\jdk-17"
set "PATH=%JAVA_HOME%\bin;C:\flutter\bin;%PATH%"
set "GRADLE_USER_HOME=%USERPROFILE%\.gradle"
set "JWT_SECRET=Fay2t4wrmmRaYYzxPACdwA/O3w+co8MwuGw/3XfPRWU="
set "ACCOUNT_SECRET=Zm9vYmFyYmF6cXV4eW9sby1rZXktMTIzNDU2Nzg="
set "BACKEND_PORT=9001"
set "DEPLOY_BACKEND_URL=https://appacademia-production-be7e.up.railway.app"
set "BACKEND_URL=http://127.0.0.1:9001"
set "HOST_IP=127.0.0.1"
set "ANDROID_BACKEND_URL=http://10.0.2.2:9001"
set "ANDROID_WS_BACKEND_URL=ws://10.0.2.2:9001/boletobancos"
set "APP_PACKAGE_ABRACO=com.washingtonclimaco.task_manager_flutter"
set "APP_PACKAGE_PORTAL=br.com.portalcont.app"
set "APP_PACKAGE_CONTA_PROPRIA=com.example.task_manager_flutter_por_cliente"
set "APP_PACKAGE_MEU_TREINO=com.washingtonclimaco.task_manager_appacademia"
set "APP_PACKAGE_SAFRA=br.com.safradireto.app"

rem Temp curto para o backend: o pipe NIO do Tomcat (Unix Domain Socket) falha
rem com "Unable to establish loopback connection" usando o temp do perfil do usuario.
if not exist "C:\Temp" mkdir "C:\Temp" >nul 2>&1
set "TMP=C:\Temp"
set "TEMP=C:\Temp"

call :DETECT_HOST_IP

:MENU
cls
echo ============================================
echo  Hub Apps - Menu Unico
echo ============================================
echo.
echo  [1] Subir backend + Abraco Contabilidade (Chrome)
echo  [2] Reiniciar backend + Abraco (matar e subir)
echo  [S] Subir SOMENTE backend (matar anterior e subir)
echo  [3] Rodar testes Selenium
echo  [4] Rodar testes Flutter HTTP
echo  [5] Rodar todos os testes
echo  [6] Build Android APK Abraco Contabilidade
echo  [7] Build + instalar Meu Treino e Safra Direto no BlueStacks (local)
echo  [8] Rodar tudo (backend + 2 Chrome + BlueStacks)
echo  [9] Matar backend + Flutter
echo  [A] Subir backend + Abraco + Portal (ambos Chrome)
echo  [B] Testar backend para BlueStacks
echo  [C] Subir um Flutter especifico no Chrome
echo  [D] Subir um Flutter especifico no Android/simulador
echo  [E] Subir tudo: backend + 2 Chrome + Meu Treino/Safra no BlueStacks
echo  [F] Build 4 APKs com backend deployado + instalar no BlueStacks
echo  [G] Build Android APK de um projeto (Local ou Remoto)
echo  [H] Atualizar todos os repositorios (git pull)
echo  [I] Subir Flutter (Chrome) apontando para Railway (sem backend local)
echo  [J] Build AAB (Play Store) com backend Railway + auto-incrementa versao
echo  [P] Build APK unico com backend deployado
echo  [K] Commitar tudo nos repositorios
echo  [L] Subir Instagram API (Python local, porta 8500)
echo  [M] Subir o App do Dono (Admin Panel no Chrome)
echo  [N] Subir Meu Treino (V003) - Web/Mobile (Local ou Railway)
echo  [R] Subir o Jarvis (assistente local - painel no navegador)
echo  [0] Sair
echo.
set "OP="
set /p "OP=Escolha: "

if /i "%OP%"=="0" exit /b 0
if /i "%OP%"=="1" (
    call :START_APP 0
    goto END_MENU
)
if /i "%OP%"=="2" (
    call :START_APP 1
    goto END_MENU
)
if /i "%OP%"=="S" (
    call :START_ONLY_BACKEND
    goto END_MENU
)
if /i "%OP%"=="3" (
    call :RUN_TESTS selenium
    goto END_MENU
)
if /i "%OP%"=="4" (
    call :RUN_TESTS flutter
    goto END_MENU
)
if /i "%OP%"=="5" (
    call :RUN_TESTS all
    goto END_MENU
)
if /i "%OP%"=="6" (
    call :BUILD_ANDROID
    goto END_MENU
)
if /i "%OP%"=="7" (
    call :BUILD_INSTALL_BLUESTACKS_APPS
    goto END_MENU
)
if /i "%OP%"=="8" (
    call :START_ALL_WITH_ANDROID
    goto END_MENU
)
if /i "%OP%"=="9" (
    call :KILL_APP
    goto END_MENU
)
if /i "%OP%"=="A" (
    call :START_ALL_FLUTTER_WEB 0
    goto END_MENU
)
if /i "%OP%"=="B" (
    call :TEST_BLUESTACKS_BACKEND
    goto END_MENU
)
if /i "%OP%"=="C" (
    call :START_ONE_FLUTTER_WEB
    goto END_MENU
)
if /i "%OP%"=="D" (
    call :START_ONE_FLUTTER_ANDROID
    goto END_MENU
)
if /i "%OP%"=="E" (
    call :START_ALL_WITH_ANDROID
    goto END_MENU
)
if /i "%OP%"=="F" (
    call :BUILD_ALL_APKS_DEPLOY
    goto END_MENU
)
if /i "%OP%"=="G" (
    call :BUILD_ONE_ANDROID_LOCAL
    goto END_MENU
)
if /i "%OP%"=="H" (
    call :GIT_PULL_ALL
    goto END_MENU
)
if /i "%OP%"=="I" (
    call :START_FLUTTER_WEB_RAILWAY
    goto END_MENU
)
if /i "%OP%"=="J" (
    call :BUILD_AAB_RAILWAY
    goto END_MENU
)
if /i "%OP%"=="P" (
    call :BUILD_ANDROID_DEPLOY
    goto END_MENU
)
if /i "%OP%"=="K" (
    call :GIT_COMMIT_ALL
    goto END_MENU
)
if /i "%OP%"=="L" (
    call :START_INSTAGRAM_API
    goto END_MENU
)
if /i "%OP%"=="M" (
    call :START_ADMIN_PANEL
    goto END_MENU
)
if /i "%OP%"=="N" (
    call :START_V003_CUSTOM
    goto END_MENU
)
if /i "%OP%"=="R" (
    call :START_JARVIS
    goto END_MENU
)
goto MENU

:END_MENU
echo.
echo ============================================
echo  Finalizado.
echo ============================================
echo.
pause
goto MENU

:CHECK_PATHS
if not defined APP_ROOT set "APP_ROOT=C:\App_Academia"
if not defined BACKEND_REPO_DIR set "BACKEND_REPO_DIR=%APP_ROOT%\AppAcademia"
call :RESOLVE_BACKEND_DIR
if not exist "%BACKEND_REPO_DIR%" (
    echo [ERRO] Pasta do repositorio backend nao encontrada: %BACKEND_REPO_DIR%
    exit /b 1
)
if not exist "%BACKEND_DIR%\pom.xml" (
    echo [ERRO] pom.xml do backend nao encontrado: %BACKEND_DIR%\pom.xml
    echo [DICA] O backend Maven deve estar em C:\App_Academia\AppAcademia ou C:\App_Academia\AppAcademia\bin.
    exit /b 1
)
if not exist "%FLUTTER_DIR%" (
    echo [ERRO] Pasta do Flutter nao encontrada: %FLUTTER_DIR%
    exit /b 1
)
if not exist "%FLUTTER_POR_CLIENTE_DIR%" (
    echo [AVISO] Pasta do Flutter por_cliente nao encontrada: %FLUTTER_POR_CLIENTE_DIR%
)
if not exist "%FLUTTER_BASE_DIR%" (
    echo [ERRO] Pasta do Flutter base nao encontrada: %FLUTTER_BASE_DIR%
    exit /b 1
)
if not exist "%FLUTTER_V003_DIR%" (
    echo [AVISO] Pasta do Flutter V003 nao encontrada: %FLUTTER_V003_DIR%
)
rem Ignorar FLUTTER_DANIEL_DIR - projeto fora do escopo
exit /b 0

:CHECK_SELENIUM
if not exist "%SELENIUM_DIR%\run_selenium_tests.ps1" (
    echo [ERRO] Harness Selenium nao encontrado: %SELENIUM_DIR%
    exit /b 1
)
exit /b 0

:PREPARE_BACKEND_ONLY_REPO
call :CHOOSE_AND_UPDATE_REPO "Backend AppAcademia" "%BACKEND_REPO_DIR%"
if errorlevel 1 exit /b 1
call :RESOLVE_BACKEND_DIR
if errorlevel 1 exit /b 1
exit /b 0

:PREPARE_START_APP_REPOS
call :CHOOSE_AND_UPDATE_REPO "Backend AppAcademia" "%BACKEND_REPO_DIR%"
if errorlevel 1 exit /b 1
call :RESOLVE_BACKEND_DIR
if errorlevel 1 exit /b 1
call :CHOOSE_AND_UPDATE_REPO "Flutter Abraco Contabilidade" "%FLUTTER_DIR%"
if errorlevel 1 exit /b 1
exit /b 0

:CHOOSE_AND_UPDATE_REPO
set "REPO_LABEL=%~1"
set "REPO_DIR=%~2"
set "SELECTED_BRANCH="
set "BRANCH_SOURCE="
set "REMOTE_BRANCH="
set "CURRENT_BRANCH="
set "BRANCH_COUNT=0"
set "REMOTE_COUNT=0"

if not exist "%REPO_DIR%\.git" (
    echo [AVISO] %REPO_LABEL% nao e um repositorio git: %REPO_DIR%
    exit /b 0
)

echo.
echo ============================================
echo  Branch - %REPO_LABEL%
echo ============================================
echo Pasta: %REPO_DIR%
cd /d "%REPO_DIR%"
for /f "usebackq delims=" %%C in (`git branch --show-current 2^>nul`) do set "CURRENT_BRANCH=%%C"
if defined CURRENT_BRANCH echo Atual: %CURRENT_BRANCH%
echo.
echo Branches locais disponiveis:
for /f "usebackq delims=" %%B in (`git branch --format^="%%(refname:short)" 2^>nul`) do (
    set /a BRANCH_COUNT+=1
    set "LOCAL_BRANCH_!BRANCH_COUNT!=%%B"
    echo  [!BRANCH_COUNT!] %%B
)

if "!BRANCH_COUNT!"=="0" (
    echo Nenhuma branch local encontrada. Mostrando remotas.
    echo.
    echo Branches remotas disponiveis:
    for /f "usebackq delims=" %%B in (`git branch -r --format^="%%(refname:short)" 2^>nul ^| findstr /v /i "origin/HEAD"`) do (
        set /a REMOTE_COUNT+=1
        set "REMOTE_BRANCH_!REMOTE_COUNT!=%%B"
        set "REMOTE_LOCAL_!REMOTE_COUNT!=%%B"
        set "REMOTE_LOCAL_!REMOTE_COUNT!=!REMOTE_LOCAL_!REMOTE_COUNT!:origin/=!"
        echo  [!REMOTE_COUNT!] %%B
    )
    if "!REMOTE_COUNT!"=="0" (
        echo [ERRO] Nenhuma branch local ou remota encontrada em %REPO_LABEL%.
        exit /b 1
    )
    echo  [0] Voltar
    set "BRANCH_CHOICE="
    set /p "BRANCH_CHOICE=Escolha a branch remota por numero ou nome: "
    if "!BRANCH_CHOICE!"=="0" exit /b 1
    call :RESOLVE_REMOTE_BRANCH "!BRANCH_CHOICE!"
    if errorlevel 1 exit /b 1
) else (
    echo  [0] Voltar
    set "BRANCH_CHOICE="
    set /p "BRANCH_CHOICE=Escolha a branch local por numero ou nome: "
    if "!BRANCH_CHOICE!"=="0" exit /b 1
    call :RESOLVE_LOCAL_BRANCH "!BRANCH_CHOICE!"
    if errorlevel 1 exit /b 1
)

call :CHECKOUT_AND_PULL_SELECTED_BRANCH
exit /b %ERRORLEVEL%

:RESOLVE_LOCAL_BRANCH
set "CHOICE=%~1"
set "SELECTED_BRANCH="
for /l %%I in (1,1,!BRANCH_COUNT!) do (
    if "!CHOICE!"=="%%I" set "SELECTED_BRANCH=!LOCAL_BRANCH_%%I!"
    if /i "!CHOICE!"=="!LOCAL_BRANCH_%%I!" set "SELECTED_BRANCH=!LOCAL_BRANCH_%%I!"
)
if not defined SELECTED_BRANCH (
    echo [ERRO] Branch local invalida: !CHOICE!
    exit /b 1
)
set "BRANCH_SOURCE=local"
exit /b 0

:RESOLVE_REMOTE_BRANCH
set "CHOICE=%~1"
set "SELECTED_BRANCH="
set "REMOTE_BRANCH="
for /l %%I in (1,1,!REMOTE_COUNT!) do (
    if "!CHOICE!"=="%%I" (
        set "REMOTE_BRANCH=!REMOTE_BRANCH_%%I!"
        set "SELECTED_BRANCH=!REMOTE_LOCAL_%%I!"
    )
    if /i "!CHOICE!"=="!REMOTE_BRANCH_%%I!" (
        set "REMOTE_BRANCH=!REMOTE_BRANCH_%%I!"
        set "SELECTED_BRANCH=!REMOTE_LOCAL_%%I!"
    )
    if /i "!CHOICE!"=="!REMOTE_LOCAL_%%I!" (
        set "REMOTE_BRANCH=!REMOTE_BRANCH_%%I!"
        set "SELECTED_BRANCH=!REMOTE_LOCAL_%%I!"
    )
)
if not defined SELECTED_BRANCH (
    echo [ERRO] Branch remota invalida: !CHOICE!
    exit /b 1
)
set "BRANCH_SOURCE=remota"
exit /b 0

:CHECKOUT_AND_PULL_SELECTED_BRANCH
if /i "%CURRENT_BRANCH%"=="%SELECTED_BRANCH%" (
    echo Branch %SELECTED_BRANCH% ja esta selecionada.
) else (
    set "HAS_CHANGES=0"
    for /f "tokens=*" %%C in ('git status --porcelain 2^>nul') do set "HAS_CHANGES=1"
    if "!HAS_CHANGES!"=="1" (
        echo [ERRO] Ha alteracoes locais em %REPO_LABEL%.
        echo Commite, descarte ou mova essas alteracoes antes de trocar de branch.
        git status --short
        exit /b 1
    )
    if /i "%BRANCH_SOURCE%"=="local" (
        echo Trocando para %SELECTED_BRANCH%...
        git checkout "%SELECTED_BRANCH%"
    ) else (
        echo Criando branch local %SELECTED_BRANCH% a partir de %REMOTE_BRANCH%...
        git checkout -b "%SELECTED_BRANCH%" "%REMOTE_BRANCH%"
    )
    if errorlevel 1 (
        echo [ERRO] Falha ao selecionar branch %SELECTED_BRANCH% em %REPO_LABEL%.
        exit /b 1
    )
)

echo Atualizando %SELECTED_BRANCH% antes de subir...
git rev-parse --abbrev-ref --symbolic-full-name @{u} >nul 2>&1
if errorlevel 1 (
    echo [AVISO] Branch %SELECTED_BRANCH% sem upstream remoto. Continuando sem pull.
) else (
    git pull --rebase --autostash
    if errorlevel 1 (
        echo [ERRO] Falha no pull de %SELECTED_BRANCH% em %REPO_LABEL%.
        exit /b 1
    )
)
exit /b 0

:RESOLVE_BACKEND_JAR
set "BACKEND_JAR="
if exist "%BACKEND_DIR%\target\AppAcademia.jar" set "BACKEND_JAR=target\AppAcademia.jar"
if not defined BACKEND_JAR if exist "%BACKEND_DIR%\target\boleto-service.jar" set "BACKEND_JAR=target\boleto-service.jar"
for /f "delims=" %%J in ('dir /b /a-d "%BACKEND_DIR%\target\*.jar" 2^>nul ^| findstr /v /i "\.original$ sources javadoc"') do (
    if not defined BACKEND_JAR set "BACKEND_JAR=target\%%J"
)
if not defined BACKEND_JAR (
    echo [ERRO] Nenhum jar encontrado em %BACKEND_DIR%\target
    exit /b 1
)
exit /b 0

:RESOLVE_BACKEND_DIR
if not defined APP_ROOT set "APP_ROOT=C:\App_Academia"
if not defined BACKEND_REPO_DIR set "BACKEND_REPO_DIR=%APP_ROOT%\AppAcademia"
set "BACKEND_DIR=%BACKEND_REPO_DIR%"
if not exist "%BACKEND_DIR%\pom.xml" if exist "%BACKEND_REPO_DIR%\bin\pom.xml" set "BACKEND_DIR=%BACKEND_REPO_DIR%\bin"
if not exist "%BACKEND_DIR%\pom.xml" if exist "%APP_ROOT%\bin\pom.xml" set "BACKEND_DIR=%APP_ROOT%\bin"
exit /b 0

:KILL_APP
echo.
echo Matando backend na porta %BACKEND_PORT%...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$procIds = Get-NetTCPConnection -LocalPort %BACKEND_PORT% -State Listen -ErrorAction SilentlyContinue | Select-Object -ExpandProperty OwningProcess -Unique; foreach ($procId in $procIds) { if ($procId -and $procId -ne 0) { Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue; Write-Host ('  PID ' + $procId + ' encerrado') } }"

echo Matando processos Flutter/Dart ligados aos projetos...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$currentPid = $pid; $parentPid = (Get-CimInstance Win32_Process -Filter ('ProcessId=' + $currentPid)).ParentProcessId; $items = Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -ne $currentPid -and $_.ProcessId -ne $parentPid -and ($_.Name -match 'flutter|dart|cmd') -and ($_.CommandLine -like '*task_manager_flutter*' -or $_.CommandLine -like '*task_manager_AppAcademiaV003*' -or $_.CommandLine -like '*task_manager_appDaniel*' -or $_.CommandLine -like '*AppAcademia*') }; foreach ($p in $items) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue; Write-Host ('  PID ' + $p.ProcessId + ' encerrado: ' + $p.Name) }"
timeout /t 2 /nobreak >nul
exit /b 0

:START_APP
call :CHECK_PATHS
if errorlevel 1 (
    echo [ERRO] CHECK_PATHS falhou - veja acima qual pasta nao existe.
    pause
    exit /b 1
)
call :PREPARE_START_APP_REPOS
if errorlevel 1 (
    echo [ERRO] Preparacao dos repositorios falhou - veja acima.
    pause
    exit /b 1
)

set "RESTART=%~1"
if "%RESTART%"=="1" call :KILL_APP

echo.
echo [DIAG] JAVA_HOME = %JAVA_HOME%
echo [DIAG] Java:
java -version
echo [DIAG] Dir: %BACKEND_DIR%

echo.
echo [1/3] Compilando backend...
cd /d "%BACKEND_DIR%"
echo [PRE-CLEAN] Removendo generated-sources e classes antigos para evitar bug MapStruct...
rmdir /s /q "target\generated-sources" 2>nul
rmdir /s /q "target\classes" 2>nul
call mvnw.cmd clean package -DskipTests
if errorlevel 1 (
    echo.
    echo [ERRO] Falha na compilacao do backend! Veja o erro acima.
    pause
    exit /b 1
)
echo Backend compilado com sucesso.
call :RESOLVE_BACKEND_JAR
if errorlevel 1 (
    pause
    exit /b 1
)

echo.
echo [2/3] Iniciando backend na porta %BACKEND_PORT%...
echo ATENCAO: o Spring Boot leva ~45 segundos para subir.
echo Acompanhe o progresso na janela "AppAcademia-Backend" que vai abrir.
echo Aguarde a mensagem: Started AppAcademiaApplication
echo.

start "AppAcademia-Backend" cmd /k "cd /d ""%BACKEND_DIR%"" && java -Djava.io.tmpdir=C:\Temp -Djdk.net.unixdomain.tmpdir=C:\Temp -Dspring.devtools.restart.enabled=false -DJWT_SECRET=%JWT_SECRET% -DACCOUNT_SECRET=%ACCOUNT_SECRET% -jar %BACKEND_JAR% --server.port=%BACKEND_PORT% --server.address=0.0.0.0 --app.base-url=%ANDROID_BACKEND_URL%/boletobancos --spring.profiles.active=dev --spring.datasource.url=jdbc:postgresql://localhost:5432/boletobancos --spring.datasource.username=postgres --spring.datasource.password=admin --logging.level.root=INFO --logging.level.br.com.appAcademia=INFO"

echo.
echo Aguardando backend ficar pronto (pode levar ate 2 minutos)...
call :WAIT_BACKEND
if errorlevel 1 (
    echo [ERRO] Backend nao respondeu em tempo. Verifique a porta 9001.
    exit /b 1
)

echo.
echo [3/3] Flutter no Chrome...
start "AppAcademia-Flutter" cmd /k "cd /d %FLUTTER_DIR% && flutter pub get && flutter run -d chrome"
echo Flutter iniciando em janela propria.

echo.
echo Backend: http://localhost:%BACKEND_PORT%
echo Backend BlueStacks: %ANDROID_BACKEND_URL%
echo Flutter: abrira no Chrome apos compilar
exit /b 0

:START_ONLY_BACKEND
call :CHECK_PATHS
if errorlevel 1 (
    echo [ERRO] CHECK_PATHS falhou - veja acima qual pasta nao existe.
    pause
    exit /b 1
)
call :PREPARE_BACKEND_ONLY_REPO
if errorlevel 1 (
    echo [ERRO] Preparacao do repositorio backend falhou - veja acima.
    pause
    exit /b 1
)

echo.
echo Matando backend anterior na porta %BACKEND_PORT%...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$procIds = Get-NetTCPConnection -LocalPort %BACKEND_PORT% -State Listen -ErrorAction SilentlyContinue | Select-Object -ExpandProperty OwningProcess -Unique; foreach ($procId in $procIds) { if ($procId -and $procId -ne 0) { Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue; Write-Host ('  PID ' + $procId + ' encerrado') } }"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$items = Get-CimInstance Win32_Process | Where-Object { ($_.Name -match 'java|cmd') -and ($_.CommandLine -like '*AppAcademia*' -or $_.CommandLine -like '*boletobancos*') -and ($_.CommandLine -like '*server.port=%BACKEND_PORT%*' -or $_.CommandLine -like '*AppAcademia.jar*') }; foreach ($p in $items) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue; Write-Host ('  PID ' + $p.ProcessId + ' encerrado: ' + $p.Name) }"
timeout /t 2 /nobreak >nul

echo.
echo [DIAG] JAVA_HOME = %JAVA_HOME%
echo [DIAG] Java:
java -version
echo [DIAG] Dir: %BACKEND_DIR%

echo.
echo [1/2] Compilando backend...
cd /d "%BACKEND_DIR%"
echo [PRE-CLEAN] Removendo generated-sources e classes antigos para evitar bug MapStruct...
rmdir /s /q "target\generated-sources" 2>nul
rmdir /s /q "target\classes" 2>nul
call mvnw.cmd clean package -DskipTests
if errorlevel 1 (
    echo.
    echo [ERRO] Falha na compilacao do backend! Veja o erro acima.
    pause
    exit /b 1
)
echo Backend compilado com sucesso.
call :RESOLVE_BACKEND_JAR
if errorlevel 1 (
    pause
    exit /b 1
)

echo.
echo [2/2] Iniciando backend na porta %BACKEND_PORT%...
echo ATENCAO: o Spring Boot leva ~45 segundos para subir.
echo Acompanhe o progresso na janela "AppAcademia-Backend" que vai abrir.
echo Aguarde a mensagem: Started AppAcademiaApplication
echo.

start "AppAcademia-Backend" cmd /k "cd /d ""%BACKEND_DIR%"" && java -Djava.io.tmpdir=C:\Temp -Djdk.net.unixdomain.tmpdir=C:\Temp -Dspring.devtools.restart.enabled=false -DJWT_SECRET=%JWT_SECRET% -DACCOUNT_SECRET=%ACCOUNT_SECRET% -jar %BACKEND_JAR% --server.port=%BACKEND_PORT% --server.address=0.0.0.0 --app.base-url=%ANDROID_BACKEND_URL%/boletobancos --spring.profiles.active=dev --spring.datasource.url=jdbc:postgresql://localhost:5432/boletobancos --spring.datasource.username=postgres --spring.datasource.password=admin --logging.level.root=INFO --logging.level.br.com.appAcademia=INFO"

echo.
echo Aguardando backend ficar pronto (pode levar ate 2 minutos)...
call :WAIT_BACKEND
if errorlevel 1 (
    echo [ERRO] Backend nao respondeu em tempo. Verifique a porta 9001.
    exit /b 1
)

echo.
echo Backend iniciado com sucesso: http://localhost:%BACKEND_PORT%
echo Backend BlueStacks: %ANDROID_BACKEND_URL%
exit /b 0

:SET_FLUTTER_PROJECT
set "PROJECT_KEY=%~1"
set "PROJECT_NAME="
set "PROJECT_DIR="
set "PROJECT_PORT="
if "%PROJECT_KEY%"=="1" (
    set "PROJECT_NAME=task_manager_AppAcademiaV003"
    set "PROJECT_DIR=%FLUTTER_V003_DIR%"
    set "PROJECT_PORT=8081"
)
if "%PROJECT_KEY%"=="2" (
    set "PROJECT_NAME=task_manager_appDaniel"
    set "PROJECT_DIR=%FLUTTER_DANIEL_DIR%"
    set "PROJECT_PORT=8082"
)
if "%PROJECT_KEY%"=="3" (
    set "PROJECT_NAME=task_manager_flutter"
    set "PROJECT_DIR=%FLUTTER_CLIENT_DIR%"
    set "PROJECT_PORT=8083"
)
if "%PROJECT_KEY%"=="4" (
    set "PROJECT_NAME=task_manager_flutter_merged_final"
    set "PROJECT_DIR=%FLUTTER_BASE_DIR%"
    set "PROJECT_PORT=8084"
)
if "%PROJECT_KEY%"=="5" (
    set "PROJECT_NAME=task_manager_flutter_por_cliente"
    set "PROJECT_DIR=%FLUTTER_POR_CLIENTE_DIR%"
    set "PROJECT_PORT=8085"
)
if "%PROJECT_KEY%"=="6" (
    set "PROJECT_NAME=task_manager_flutter_emitai"
    set "PROJECT_DIR=%FLUTTER_EMITAI_DIR%"
    set "PROJECT_PORT=8086"
)
if not defined PROJECT_DIR (
    echo [ERRO] Projeto invalido: %PROJECT_KEY%
    exit /b 1
)
exit /b 0

:PICK_FLUTTER_PROJECT
echo.
echo Escolha o projeto Flutter:
echo  [1] task_manager_appAcademiaV003
echo  [2] task_manager_app_daniel
echo  [3] task_manager_flutter
echo  [4] task_manager_flutter_merged_final
echo  [5] task_manager_flutter_por_cliente
echo  [6] task_manager_flutter_emitai
echo  [0] Voltar
choice /c 1234560 /n /m "Projeto: "
if "%ERRORLEVEL%"=="7" exit /b 1
call :SET_FLUTTER_PROJECT %ERRORLEVEL%
exit /b %ERRORLEVEL%

:START_ONE_FLUTTER_WEB
call :CHECK_PATHS
if errorlevel 1 exit /b 1
call :PICK_FLUTTER_PROJECT
if errorlevel 1 exit /b 1
call :START_FLUTTER_WEB "%PROJECT_NAME%" "%PROJECT_DIR%" "%PROJECT_PORT%"
exit /b %ERRORLEVEL%

:START_ALL_FLUTTER_WEB
call :CHECK_PATHS
if errorlevel 1 exit /b 1
set "RESTART=%~1"
if "%RESTART%"=="1" call :KILL_APP
call :START_BACKEND_ONLY
if errorlevel 1 exit /b 1
call :START_FLUTTER_WEB "Abraco-Contabilidade" "%FLUTTER_CLIENT_DIR%" "8083"
call :START_FLUTTER_WEB "Portal-Cont" "%FLUTTER_BASE_DIR%" "8084"
echo.
echo Portas web:
echo  Abraco Contabilidade : http://localhost:8083
echo  Portal Cont          : http://localhost:8084
exit /b 0

:START_ALL_WITH_ANDROID
call :START_ALL_FLUTTER_WEB 0
if errorlevel 1 exit /b 1
echo.
echo BlueStacks: buildando e instalando Meu Treino e Safra Direto com backend local.
call :BUILD_INSTALL_BLUESTACKS_APPS
exit /b %ERRORLEVEL%

:START_ONE_FLUTTER_ANDROID
call :CHECK_PATHS
if errorlevel 1 exit /b 1
call :PICK_FLUTTER_PROJECT
if errorlevel 1 exit /b 1
call :START_BACKEND_ONLY
if errorlevel 1 exit /b 1
call :ENSURE_BLUESTACKS_ADB
if errorlevel 1 exit /b 1
flutter devices | findstr /i "android" >nul
if errorlevel 1 (
    echo.
    echo Nenhum Android conectado. Tentando iniciar o emulador flutter_emulator...
    flutter emulators --launch flutter_emulator
    echo Aguardando Android aparecer...
    set "ANDROID_OK="
    for /l %%i in (1,1,24) do if not defined ANDROID_OK (
        timeout /t 5 /nobreak >nul
        flutter devices | findstr /i "android" >nul && set "ANDROID_OK=1"
    )
    if not defined ANDROID_OK (
        echo [ERRO] Nenhum Android/simulador ficou disponivel em 2 minutos.
        exit /b 1
    )
)
start "AppAcademia-%PROJECT_NAME%-Android" cmd /k "cd /d %PROJECT_DIR% && flutter pub get && flutter run -d 127.0.0.1:5555 --device-timeout 120 --dart-define=BACKEND_URL=%ANDROID_BACKEND_URL%"
echo %PROJECT_NAME% iniciando no Android/simulador.
exit /b %ERRORLEVEL%

:BUILD_ONE_ANDROID_LOCAL
call :CHECK_PATHS
if errorlevel 1 exit /b 1
call :DETECT_HOST_IP
call :PICK_FLUTTER_PROJECT_FULL
if errorlevel 1 exit /b 1

echo.
echo Escolha o ambiente (Backend) do APK:
echo  [1] Local (http://127.0.0.1:%BACKEND_PORT%)
echo  [2] Remoto (Railway - %DEPLOY_BACKEND_URL%)
echo  [0] Voltar
choice /c 120 /n /m "Ambiente: "
if "!ERRORLEVEL!"=="3" exit /b 1
set "BACKEND_CHOICE=!ERRORLEVEL!"

call :ENSURE_BLUESTACKS_ADB
if errorlevel 1 exit /b 1

if "!BACKEND_CHOICE!"=="2" (
    set "BUILD_BACKEND_URL=%DEPLOY_BACKEND_URL%"
    set "BUILD_WS_URL=wss://appacademia-production-be7e.up.railway.app/boletobancos"
    call :BUILD_ANDROID_PROJECT_DEPLOY "%PROJECT_LABEL%" "%PROJECT_DIR%" "%PROJECT_APK_PREFIX%" "%PROJECT_PACKAGE%"
    exit /b !ERRORLEVEL!
)

call :BUILD_ANDROID_PROJECT_LOCAL "%PROJECT_LABEL%" "%PROJECT_DIR%" "%PROJECT_APK_PREFIX%" "%PROJECT_PACKAGE%"
exit /b !ERRORLEVEL!

:PICK_FLUTTER_PROJECT_FULL
echo.
echo Escolha o projeto Flutter:
echo  [1] Abraco Contabilidade (task_manager_flutter)
echo  [2] Portal Contabilidade (task_manager_flutter_merged_final)
echo  [3] Meu Treino (task_manager_AppAcademiaV003)
echo  [4] Safra Direto (task_manager_appDaniel)
echo  [5] Conta Propria (task_manager_flutter_por_cliente)
echo  [0] Voltar
choice /c 123450 /n /m "Projeto: "
if "%ERRORLEVEL%"=="6" exit /b 1
call :SET_FLUTTER_PROJECT_FULL %ERRORLEVEL%
exit /b %ERRORLEVEL%

:SET_FLUTTER_PROJECT_FULL
set "PROJECT_KEY=%~1"
set "PROJECT_LABEL="
set "PROJECT_DIR="
set "PROJECT_APK_PREFIX="
set "PROJECT_PACKAGE="
if "%PROJECT_KEY%"=="1" (
    set "PROJECT_LABEL=Abraco Contabilidade"
    set "PROJECT_DIR=%FLUTTER_CLIENT_DIR%"
    set "PROJECT_APK_PREFIX=Abraco"
    set "PROJECT_PACKAGE=%APP_PACKAGE_ABRACO%"
)
if "%PROJECT_KEY%"=="2" (
    set "PROJECT_LABEL=Portal Contabilidade"
    set "PROJECT_DIR=%FLUTTER_BASE_DIR%"
    set "PROJECT_APK_PREFIX=Portal"
    set "PROJECT_PACKAGE=%APP_PACKAGE_PORTAL%"
)
if "%PROJECT_KEY%"=="3" (
    set "PROJECT_LABEL=Meu Treino"
    set "PROJECT_DIR=%FLUTTER_V003_DIR%"
    set "PROJECT_APK_PREFIX=MeuTreino"
    set "PROJECT_PACKAGE=%APP_PACKAGE_MEU_TREINO%"
)
if "%PROJECT_KEY%"=="4" (
    set "PROJECT_LABEL=Safra Direto"
    set "PROJECT_DIR=%FLUTTER_DANIEL_DIR%"
    set "PROJECT_APK_PREFIX=SafraDireto"
    set "PROJECT_PACKAGE=%APP_PACKAGE_SAFRA%"
)
if "%PROJECT_KEY%"=="5" (
    set "PROJECT_LABEL=Conta Propria"
    set "PROJECT_DIR=%FLUTTER_POR_CLIENTE_DIR%"
    set "PROJECT_APK_PREFIX=ContaPropria"
    set "PROJECT_PACKAGE=%APP_PACKAGE_CONTA_PROPRIA%"
)
if not defined PROJECT_DIR (
    echo [ERRO] Projeto invalido: %PROJECT_KEY%
    exit /b 1
)
exit /b 0

:BUILD_ANDROID_PROJECT_LOCAL
set "BUILD_APP_LABEL=%~1"
set "BUILD_APP_DIR=%~2"
set "BUILD_APK_PREFIX=%~3"
set "BUILD_APP_PACKAGE=%~4"
set "BUILD_APK_DEST=%DESKTOP%\%BUILD_APK_PREFIX%_local.apk"

if not exist "%BUILD_APP_DIR%" (
    echo [ERRO] Pasta Flutter nao encontrada: %BUILD_APP_DIR%
    exit /b 1
)

echo.
echo ============================================
echo  Build Android - %BUILD_APP_LABEL% (backend local)
echo ============================================
echo Backend: http://127.0.0.1:%BACKEND_PORT% (via adb reverse)
cd /d "%BUILD_APP_DIR%"
call flutter pub get
if errorlevel 1 (
    echo [ERRO] flutter pub get falhou em %BUILD_APP_LABEL%.
    exit /b 1
)
if /i "%~5"=="preservar" (
    call flutter build apk --debug --dart-define=FORCE_LOGIN_ON_START=true
) else (
    call flutter build apk --debug
)
if errorlevel 1 (
    echo [ERRO] Build falhou em %BUILD_APP_LABEL%.
    exit /b 1
)
copy /y "build\app\outputs\flutter-apk\app-debug.apk" "%BUILD_APK_DEST%" >nul
if errorlevel 1 (
    echo [ERRO] Falha ao copiar APK %BUILD_APP_LABEL% para o Desktop.
    exit /b 1
)
echo.
echo APK gerado: %BUILD_APK_DEST%
echo Backend: http://127.0.0.1:%BACKEND_PORT% (configuracao local padrao)
if /i "%~5"=="preservar" (
    echo Configurando adb reverse antes de abrir o app...
    "%ADB%" -s 127.0.0.1:5555 reverse tcp:%BACKEND_PORT% tcp:%BACKEND_PORT%
    if errorlevel 1 (
        echo [ERRO] Falha no adb reverse para o BlueStacks. O app nao foi aberto.
        exit /b 1
    )
    call :INSTALL_V003_APK_PRESERVING_DATA "%BUILD_APK_DEST%" "%BUILD_APP_DIR%\build\app\outputs\apk\debug\output-metadata.json"
    exit /b !ERRORLEVEL!
)
call :INSTALL_APK_FILE "%BUILD_APK_DEST%" "%BUILD_APP_PACKAGE%" "%BUILD_APP_LABEL%"
if errorlevel 1 exit /b 1
echo.
echo Configurando adb reverse para BlueStacks acessar backend local...
"%ADB%" -s 127.0.0.1:5555 reverse tcp:%BACKEND_PORT% tcp:%BACKEND_PORT% >nul 2>&1
if errorlevel 1 (
    "%ADB%" reverse tcp:%BACKEND_PORT% tcp:%BACKEND_PORT% >nul 2>&1
)
echo adb reverse tcp:%BACKEND_PORT% configurado.
echo.
echo Limpando dados do app para forcar login limpo...
"%ADB%" -s 127.0.0.1:5555 shell pm clear %BUILD_APP_PACKAGE% >nul 2>&1
if errorlevel 1 (
    "%ADB%" shell pm clear %BUILD_APP_PACKAGE% >nul 2>&1
)
echo Dados limpos - app vai abrir na tela de login.
echo.
echo Abrindo %BUILD_APP_LABEL%...
"%ADB%" -s 127.0.0.1:5555 shell monkey -p %BUILD_APP_PACKAGE% -c android.intent.category.LAUNCHER 1 >nul 2>&1
if errorlevel 1 (
    "%ADB%" shell monkey -p %BUILD_APP_PACKAGE% -c android.intent.category.LAUNCHER 1 >nul 2>&1
)
exit /b 0

:START_BACKEND_ONLY
echo.
echo Backend na porta %BACKEND_PORT%...
powershell -NoProfile -ExecutionPolicy Bypass -Command "if (Get-NetTCPConnection -LocalPort %BACKEND_PORT% -State Listen -ErrorAction SilentlyContinue) { exit 0 } else { exit 1 }"
if errorlevel 1 (
    call :RESOLVE_BACKEND_JAR
    if errorlevel 1 exit /b 1
    start "AppAcademia-Backend" cmd /k "cd /d ""%BACKEND_DIR%"" && java -Djava.io.tmpdir=C:\Temp -Djdk.net.unixdomain.tmpdir=C:\Temp -Dspring.devtools.restart.enabled=false -DJWT_SECRET=%JWT_SECRET% -DACCOUNT_SECRET=%ACCOUNT_SECRET% -jar !BACKEND_JAR! --server.port=%BACKEND_PORT% --server.address=0.0.0.0 --app.base-url=%ANDROID_BACKEND_URL%/boletobancos --spring.profiles.active=dev --spring.datasource.url=jdbc:postgresql://localhost:5432/boletobancos --spring.datasource.username=postgres --spring.datasource.password=admin"
    echo Backend iniciando em janela propria.
) else (
    echo Backend ja esta rodando.
)
exit /b 0

:START_FLUTTER_WEB
set "RUN_NAME=%~1"
set "RUN_DIR=%~2"
set "RUN_PORT=%~3"
if not exist "%RUN_DIR%" (
    echo [ERRO] Pasta Flutter nao encontrada: %RUN_DIR%
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -Command "$needle = '%RUN_DIR:\=\\%'; $items = Get-CimInstance Win32_Process | Where-Object { ($_.Name -match 'flutter|dart|cmd') -and ($_.CommandLine -like ('*' + $needle + '*')) }; if ($items) { exit 0 } else { exit 1 }"
if errorlevel 1 (
    start "AppAcademia-%RUN_NAME%-Web" cmd /k "cd /d %RUN_DIR% && flutter pub get && flutter run -d chrome --web-port %RUN_PORT% --dart-define=BACKEND_URL=%BACKEND_URL%"
    echo %RUN_NAME% iniciando no Chrome em http://localhost:%RUN_PORT%
) else (
    echo %RUN_NAME% parece ja estar rodando.
)
exit /b 0

:ENSURE_ANDROID_DEVICE
flutter devices | findstr /i "android" >nul
if not errorlevel 1 exit /b 0
echo.
echo Nenhum Android conectado. Tentando iniciar o emulador flutter_emulator...
flutter emulators --launch flutter_emulator
echo Aguardando Android aparecer...
set /a ANDROID_WAIT=0
:WAIT_ANDROID_DEVICE
set /a ANDROID_WAIT+=1
flutter devices | findstr /i "android" >nul
if not errorlevel 1 exit /b 0
if %ANDROID_WAIT% GEQ 24 (
    echo [ERRO] Nenhum Android/simulador ficou disponivel em 2 minutos.
    exit /b 1
)
timeout /t 5 /nobreak >nul
goto WAIT_ANDROID_DEVICE

:START_FLUTTER_ANDROID
set "RUN_NAME=%~1"
set "RUN_DIR=%~2"
flutter devices | findstr /i "android" >nul
if not errorlevel 1 goto ANDROID_START_RUN
echo.
echo Nenhum Android conectado. Tentando iniciar o emulador flutter_emulator...
flutter emulators --launch flutter_emulator
echo Aguardando Android aparecer...
set /a ANDROID_WAIT=0
:WAIT_ANDROID_START
set /a ANDROID_WAIT+=1
flutter devices | findstr /i "android" >nul
if not errorlevel 1 goto ANDROID_START_RUN
if %ANDROID_WAIT% GEQ 24 goto ANDROID_START_TIMEOUT
timeout /t 5 /nobreak >nul
goto WAIT_ANDROID_START
:ANDROID_START_TIMEOUT
echo [ERRO] Nenhum Android/simulador ficou disponivel em 2 minutos.
exit /b 1
:ANDROID_START_RUN
start "AppAcademia-%RUN_NAME%-Android" cmd /k "cd /d %RUN_DIR% && flutter pub get && flutter run -d 127.0.0.1:5555 --device-timeout 120 --dart-define=BACKEND_URL=%ANDROID_BACKEND_URL%"
echo %RUN_NAME% iniciando no Android/simulador.
exit /b 0

:TEST_BLUESTACKS_BACKEND
call :DETECT_HOST_IP
echo.
echo Testando backend pelo endereco usado no BlueStacks:
echo %ANDROID_BACKEND_URL%
echo.
curl -s --max-time 5 %ANDROID_BACKEND_URL%/boletobancos/rest/auth/login >nul 2>&1
if errorlevel 1 (
    echo [ERRO] O Windows nao respondeu nesse IP/porta.
    echo Confira se o backend esta rodando e se o Firewall liberou a porta %BACKEND_PORT%.
    exit /b 1
)
echo Backend acessivel pelo IP da maquina.
exit /b 0

:WAIT_BACKEND
echo.
echo Aguardando backend em %BACKEND_URL% ...
set /a TENTATIVA=0
:WAIT_BACKEND_LOOP
set /a TENTATIVA+=1
curl -s --max-time 3 %BACKEND_URL%/boletobancos/rest/auth/login >nul 2>&1
if not errorlevel 1 (
    echo Backend OK.
    exit /b 0
)
if %TENTATIVA% GEQ 24 (
    echo [ERRO] Backend nao respondeu em 2 minutos.
    exit /b 1
)
echo [%TENTATIVA%/24] Backend ainda iniciando... aguardando 5s
timeout /t 5 /nobreak >nul
goto WAIT_BACKEND_LOOP

:START_FLUTTER_WEB_HEADLESS
echo Iniciando Flutter Web servidor (porta 5200) para testes Selenium...
start "AppAcademia-Flutter-Selenium" cmd /k "cd /d "%FLUTTER_DIR%" && flutter run -d web-server --web-port 5200 --web-hostname 0.0.0.0"
exit /b 0

:WAIT_FLUTTER_WEB
echo.
echo Aguardando Flutter Web em http://localhost:5200 ...
set /a FWAIT=0
:WAIT_FLUTTER_WEB_LOOP
set /a FWAIT+=1
curl -s --max-time 3 http://localhost:5200 >nul 2>&1
if not errorlevel 1 (
    echo Flutter Web OK na porta 5200.
    exit /b 0
)
if %FWAIT% GEQ 36 (
    echo [ERRO] Flutter Web nao respondeu em 3 minutos - verifique se compilou corretamente.
    exit /b 1
)
echo [%FWAIT%/36] Flutter Web ainda compilando... aguardando 5s
timeout /t 5 /nobreak >nul
goto WAIT_FLUTTER_WEB_LOOP

:RUN_TESTS
call :CHECK_PATHS
if errorlevel 1 exit /b 1
call :CHECK_SELENIUM
if errorlevel 1 exit /b 1
call :WAIT_BACKEND
if errorlevel 1 exit /b 1

set "MODE=%~1"
set "FLUTTER_STATUS=N/A"
set "SELENIUM_STATUS=N/A"

if /i "%MODE%"=="flutter" goto TEST_FLUTTER
if /i "%MODE%"=="selenium" goto TEST_SELENIUM
if /i "%MODE%"=="all" goto TEST_FLUTTER
echo [ERRO] Modo de teste invalido: %MODE%
exit /b 1

:TEST_FLUTTER
echo.
echo ============================================
echo  Testes Flutter HTTP
echo ============================================
cd /d "%FLUTTER_DIR%"
call flutter test full_system_crud_test.dart --dart-define=BACKEND_URL=%BACKEND_URL% --reporter=expanded --timeout=60s
if errorlevel 1 (
    set "FLUTTER_STATUS=FALHOU"
) else (
    set "FLUTTER_STATUS=PASSOU"
)
if /i "%MODE%"=="flutter" goto TEST_SUMMARY

:TEST_SELENIUM
echo.
echo ============================================
echo  Testes Selenium (Python + pytest)
echo ============================================
where python >nul 2>&1
if errorlevel 1 (
    echo [ERRO] Python nao encontrado no PATH.
    set "SELENIUM_STATUS=ERRO-PYTHON"
    goto TEST_SUMMARY
)
where pytest >nul 2>&1
if errorlevel 1 (
    echo [AVISO] pytest nao encontrado. Instalando dependencias...
    cd /d "%APP_ROOT%\tests_selenium"
    python -m pip install -r requirements.txt --quiet
)
rem — Verifica se backend esta respondendo (necessario para Selenium)
curl -s --max-time 3 %BACKEND_URL%/boletobancos/rest/auth/login >nul 2>&1
if errorlevel 1 (
    echo [ERRO] Backend nao respondeu em %BACKEND_URL%
    echo [AVISO] Certifique-se que backend esta rodando (opcao 1 ou 2)
    set "SELENIUM_STATUS=ERRO-BACKEND"
    goto TEST_SUMMARY
)
echo Backend respondendo OK em %BACKEND_URL%
echo.
echo Iniciando suite Selenium (12 testes, ~15 minutos)...
echo.
cd /d "%APP_ROOT%\tests_selenium"
pytest test_*.py -v --tb=short
if errorlevel 1 (
    set "SELENIUM_STATUS=FALHOU"
) else (
    set "SELENIUM_STATUS=PASSOU"
)

:TEST_SUMMARY
echo.
echo ============================================
echo  Resultado dos testes
echo ============================================
if not "%FLUTTER_STATUS%"=="N/A" echo Flutter HTTP : %FLUTTER_STATUS%
if not "%SELENIUM_STATUS%"=="N/A" echo Selenium UI : %SELENIUM_STATUS%

if "%FLUTTER_STATUS%"=="FALHOU" exit /b 1
if "%SELENIUM_STATUS%"=="FALHOU" exit /b 1
if "%SELENIUM_STATUS%"=="ERRO-PYTHON" exit /b 1
exit /b 0

:BUILD_ANDROID
call :CHECK_PATHS
if errorlevel 1 exit /b 1
set "BUILD_BACKEND_URL=%ANDROID_BACKEND_URL%"
set "BUILD_PROFILE=local"
goto BUILD_ANDROID_WITH_PROFILE

:BUILD_ANDROID_DEPLOY
call :CHECK_PATHS
if errorlevel 1 exit /b 1
set "BUILD_BACKEND_URL=%DEPLOY_BACKEND_URL%"
set "BUILD_PROFILE=deployado"

:BUILD_ANDROID_WITH_PROFILE

cd /d "%FLUTTER_DIR%"
set "VERSION=unknown"
set "FULL_VER="
for /f "tokens=2 delims=: " %%V in ('findstr /b "version:" pubspec.yaml') do set "FULL_VER=%%V"
for /f "tokens=1 delims=+" %%V in ("!FULL_VER!") do set "VERSION=%%V"

set "APK_NAME=AppAcademia_%VERSION%.apk"
set "APK_DEST=%DESKTOP%\%APK_NAME%"

echo.
echo Versao  : %VERSION%
echo APK     : %APK_NAME%
echo Perfil  : %BUILD_PROFILE%
echo Backend : %BUILD_BACKEND_URL%
echo.

echo [1/2] flutter pub get...
call flutter pub get
if errorlevel 1 (
    echo [ERRO] flutter pub get falhou.
    exit /b 1
)

echo.
echo [2/2] Buildando APK debug...
call flutter build apk --debug --dart-define=BACKEND_URL=%BUILD_BACKEND_URL%
if errorlevel 1 (
    echo [ERRO] Build falhou.
    exit /b 1
)

copy /y "build\app\outputs\flutter-apk\app-debug.apk" "%APK_DEST%" >nul
if errorlevel 1 (
    echo [ERRO] Falha ao copiar APK para o Desktop.
    exit /b 1
)

echo APK gerado: %APK_DEST%
exit /b 0

:BUILD_INSTALL_BLUESTACKS_APPS
call :CHECK_PATHS
if errorlevel 1 exit /b 1
call :DETECT_HOST_IP
call :START_BACKEND_ONLY
if errorlevel 1 exit /b 1
call :ENSURE_BLUESTACKS_ADB
if errorlevel 1 exit /b 1
call :BUILD_ANDROID_PROJECT "MeuTreino" "%FLUTTER_V003_DIR%" "MeuTreino" "%APP_PACKAGE_MEU_TREINO%"
if errorlevel 1 exit /b 1
call :BUILD_ANDROID_PROJECT "SafraDireto" "%FLUTTER_DANIEL_DIR%" "SafraDireto" "%APP_PACKAGE_SAFRA%"
if errorlevel 1 exit /b 1
echo.
echo BlueStacks atualizado com Meu Treino e Safra Direto.
exit /b 0

:BUILD_ANDROID_PROJECT
set "BUILD_APP_LABEL=%~1"
set "BUILD_APP_DIR=%~2"
set "BUILD_APK_PREFIX=%~3"
set "BUILD_APP_PACKAGE=%~4"
set "BUILD_APK_DEST=%DESKTOP%\%BUILD_APK_PREFIX%_local.apk"

if not exist "%BUILD_APP_DIR%" (
    echo [ERRO] Pasta Flutter nao encontrada: %BUILD_APP_DIR%
    exit /b 1
)

echo.
echo ============================================
echo  Build Android - %BUILD_APP_LABEL%
echo ============================================
echo Backend Android: %ANDROID_BACKEND_URL%
cd /d "%BUILD_APP_DIR%"
call flutter pub get
if errorlevel 1 (
    echo [ERRO] flutter pub get falhou em %BUILD_APP_LABEL%.
    exit /b 1
)
call flutter build apk --debug --dart-define=BACKEND_URL=%ANDROID_BACKEND_URL% --dart-define=WS_BACKEND_URL=%ANDROID_WS_BACKEND_URL%
if errorlevel 1 (
    echo [ERRO] Build falhou em %BUILD_APP_LABEL%.
    exit /b 1
)
copy /y "build\app\outputs\flutter-apk\app-debug.apk" "%BUILD_APK_DEST%" >nul
if errorlevel 1 (
    echo [ERRO] Falha ao copiar APK %BUILD_APP_LABEL% para o Desktop.
    exit /b 1
)
call :INSTALL_APK_FILE "%BUILD_APK_DEST%" "%BUILD_APP_PACKAGE%" "%BUILD_APP_LABEL%"
exit /b %ERRORLEVEL%

:BUILD_ALL_APKS_DEPLOY
call :CHECK_PATHS
if errorlevel 1 exit /b 1
call :DETECT_HOST_IP
call :ENSURE_BLUESTACKS_ADB
if errorlevel 1 exit /b 1

set "BUILD_BACKEND_URL=%DEPLOY_BACKEND_URL%"
set "DEPLOY_HOST=appacademia-production-be7e.up.railway.app"
set "BUILD_WS_URL=wss://%DEPLOY_HOST%/boletobancos"

echo.
echo ============================================
echo  Build 4 APKs com backend DEPLOYADO
echo ============================================
echo Backend : %BUILD_BACKEND_URL%
echo.
echo Os APKs serao copiados para o Desktop e instalados no BlueStacks.
echo.

call :BUILD_ANDROID_PROJECT_DEPLOY "Abraco" "%FLUTTER_CLIENT_DIR%" "Abraco" "%APP_PACKAGE_ABRACO%"
if errorlevel 1 exit /b 1
call :BUILD_ANDROID_PROJECT_DEPLOY "Portal" "%FLUTTER_BASE_DIR%" "Portal" "%APP_PACKAGE_PORTAL%"
if errorlevel 1 exit /b 1
call :BUILD_ANDROID_PROJECT_DEPLOY "MeuTreino" "%FLUTTER_V003_DIR%" "MeuTreino" "%APP_PACKAGE_MEU_TREINO%"
if errorlevel 1 exit /b 1
call :BUILD_ANDROID_PROJECT_DEPLOY "SafraDireto" "%FLUTTER_DANIEL_DIR%" "SafraDireto" "%APP_PACKAGE_SAFRA%"
if errorlevel 1 exit /b 1

echo.
echo ============================================
echo  4 APKs buildados e instalados no BlueStacks!
echo ============================================
exit /b 0

:BUILD_ANDROID_PROJECT_DEPLOY
set "BUILD_APP_LABEL=%~1"
set "BUILD_APP_DIR=%~2"
set "BUILD_APK_PREFIX=%~3"
set "BUILD_APP_PACKAGE=%~4"
set "BUILD_APK_DEST=%DESKTOP%\%BUILD_APK_PREFIX%_deploy.apk"

if not exist "%BUILD_APP_DIR%" (
    echo [ERRO] Pasta Flutter nao encontrada: %BUILD_APP_DIR%
    exit /b 1
)

echo.
echo ============================================
echo  Build Android - %BUILD_APP_LABEL% (deployado)
echo ============================================
echo Backend: %BUILD_BACKEND_URL%
cd /d "%BUILD_APP_DIR%"
call flutter pub get
if errorlevel 1 (
    echo [ERRO] flutter pub get falhou em %BUILD_APP_LABEL%.
    exit /b 1
)
call flutter build apk --debug --dart-define=BACKEND_URL=%BUILD_BACKEND_URL% --dart-define=BACKEND_CONTEXT_PATH= --dart-define=WS_BACKEND_URL=%BUILD_WS_URL%
if errorlevel 1 (
    echo [ERRO] Build falhou em %BUILD_APP_LABEL%.
    exit /b 1
)
copy /y "build\app\outputs\flutter-apk\app-debug.apk" "%BUILD_APK_DEST%" >nul
if errorlevel 1 (
    echo [ERRO] Falha ao copiar APK %BUILD_APP_LABEL% para o Desktop.
    exit /b 1
)
echo APK gerado: %BUILD_APK_DEST%
if /i "%~5"=="preservar" (
    call :INSTALL_V003_APK_PRESERVING_DATA "%BUILD_APK_DEST%" "%BUILD_APP_DIR%\build\app\outputs\apk\debug\output-metadata.json"
    exit /b !ERRORLEVEL!
)
call :INSTALL_APK_FILE "%BUILD_APK_DEST%" "%BUILD_APP_PACKAGE%" "%BUILD_APP_LABEL%"
exit /b %ERRORLEVEL%

:ENSURE_BLUESTACKS_ADB
if not exist "%ADB%" (
    echo [ERRO] ADB nao encontrado: %ADB%
    exit /b 1
)
echo.
echo Verificando BlueStacks 5...
tasklist /fi "imagename eq HD-Player.exe" 2>nul | find "HD-Player.exe" >nul
if errorlevel 1 (
    echo BlueStacks nao esta rodando. Iniciando...
    start "" "C:\Program Files\BlueStacks_nxt\HD-Player.exe"
    echo Aguardando BlueStacks inicializar...
    timeout /t 30 /nobreak >nul
) else (
    echo BlueStacks ja esta rodando.
)
echo.
echo Conectando ADB ao BlueStacks...
echo Se necessario, no BlueStacks ative: Configuracoes ^> Avancado ^> ADB.
set /a TENTATIVA=0
:TENTA_BS_ADB
set /a TENTATIVA+=1
"%ADB%" connect 127.0.0.1:5555 >nul 2>&1
"%ADB%" devices 2>nul | find "5555" >nul
if not errorlevel 1 goto BS_ADB_OK
if %TENTATIVA% GEQ 6 (
    echo [ERRO] Nao foi possivel conectar ao BlueStacks via ADB.
    exit /b 1
)
echo Tentativa %TENTATIVA%/6 - aguardando 5s...
timeout /t 5 /nobreak >nul
goto TENTA_BS_ADB

:BS_ADB_OK
echo BlueStacks conectado via ADB.
if /i "%~1"=="preservar" exit /b 0
call :CLEANUP_LEGACY_APPS
exit /b 0

:CLEANUP_LEGACY_APPS
rem O app "Abraco Contabilidade" trocou de applicationId em algum momento
rem (entre com.washingtonclimaco.task_manager_flutter e br.com.abracocontabilidade.app).
rem O Android trata isso como apps DIFERENTES: "adb install -r" nunca substitui
rem o app antigo, que fica esquecido no BlueStacks com o icone generico
rem "task_manager_flutter" e codigo/backend antigos (causa de "Incorrect email or
rem password" ao tentar logar nele em vez do app novo). Remove o residuo aqui,
rem antes de qualquer instalacao, para nao confundir o usuario com 2 icones iguais.
"%ADB%" -s 127.0.0.1:5555 shell pm uninstall br.com.abracocontabilidade.app >nul 2>&1
exit /b 0

:INSTALL_V003_APK_PRESERVING_DATA
set "INSTALL_APK=%~1"
set "INSTALL_METADATA=%~2"
set "INSTALL_PACKAGE="
if not exist "%INSTALL_APK%" (
    echo [ERRO] APK nao encontrado: %INSTALL_APK%
    exit /b 1
)
if not exist "%INSTALL_METADATA%" (
    echo [ERRO] Metadados do APK nao encontrados: %INSTALL_METADATA%
    exit /b 1
)
for /f "usebackq delims=" %%P in (`powershell -NoProfile -Command "$ErrorActionPreference='Stop'; $id=(ConvertFrom-Json -InputObject (Get-Content -Raw -LiteralPath $env:INSTALL_METADATA)).applicationId; if ($id -match '^[a-zA-Z][a-zA-Z0-9_]*([.][a-zA-Z][a-zA-Z0-9_]*)+$') { $id } else { exit 1 }"`) do set "INSTALL_PACKAGE=%%P"
if not defined INSTALL_PACKAGE (
    echo [ERRO] Nao foi possivel ler applicationId valido dos metadados do APK.
    exit /b 1
)
echo Atualizando %INSTALL_PACKAGE% no BlueStacks sem apagar dados...
"%ADB%" -s 127.0.0.1:5555 install -r "%INSTALL_APK%"
if errorlevel 1 (
    echo [ERRO] Falha ao atualizar o APK. Os dados existentes foram preservados; nenhuma desinstalacao foi executada.
    exit /b 1
)
echo Reiniciando %INSTALL_PACKAGE% sem apagar dados...
"%ADB%" -s 127.0.0.1:5555 shell am force-stop %INSTALL_PACKAGE%
if errorlevel 1 (
    echo [ERRO] APK instalado, mas nao foi possivel encerrar a instancia anterior de %INSTALL_PACKAGE%.
    exit /b 1
)
echo Iniciando %INSTALL_PACKAGE%...
"%ADB%" -s 127.0.0.1:5555 shell monkey -p %INSTALL_PACKAGE% -c android.intent.category.LAUNCHER 1
if errorlevel 1 (
    echo [ERRO] APK instalado, mas nao foi possivel abrir %INSTALL_PACKAGE%.
    exit /b 1
)
exit /b 0

:INSTALL_APK_FILE
set "INSTALL_APK=%~1"
set "INSTALL_PACKAGE=%~2"
set "INSTALL_LABEL=%~3"
if not exist "%INSTALL_APK%" (
    echo [ERRO] APK nao encontrado: %INSTALL_APK%
    exit /b 1
)
echo.
echo Desinstalando versao anterior de %INSTALL_LABEL%...
"%ADB%" -s 127.0.0.1:5555 shell pm uninstall %INSTALL_PACKAGE% >nul 2>&1
echo Instalando %INSTALL_LABEL% no BlueStacks...
"%ADB%" -s 127.0.0.1:5555 install "%INSTALL_APK%"
if errorlevel 1 (
    echo [ERRO] Falha na instalacao de %INSTALL_LABEL%.
    exit /b 1
)
echo Iniciando %INSTALL_LABEL%...
"%ADB%" -s 127.0.0.1:5555 shell monkey -p %INSTALL_PACKAGE% -c android.intent.category.LAUNCHER 1 >nul 2>&1
exit /b 0

:INSTALL_BLUESTACKS
set "APK="
set "APK_NAME="
for /f "delims=" %%F in ('dir /b /o-d "%DESKTOP%\AppAcademia_*.apk" 2^>nul') do (
    if not defined APK (
        set "APK=%DESKTOP%\%%F"
        set "APK_NAME=%%F"
    )
)

if not defined APK (
    echo [ERRO] Nenhum APK AppAcademia_*.apk encontrado no Desktop.
    echo Rode a opcao 6 primeiro.
    exit /b 1
)

if not exist "%ADB%" (
    echo [ERRO] ADB nao encontrado: %ADB%
    exit /b 1
)

echo.
echo APK encontrado: %APK_NAME%
echo.
echo [1/4] Verificando BlueStacks...
tasklist /fi "imagename eq HD-Player.exe" 2>nul | find "HD-Player.exe" >nul
if errorlevel 1 (
    echo BlueStacks nao esta rodando. Iniciando...
    start "" "C:\Program Files\BlueStacks_nxt\HD-Player.exe"
    echo Aguardando BlueStacks inicializar...
    timeout /t 30 /nobreak >nul
) else (
    echo BlueStacks ja esta rodando.
)

echo.
echo [2/4] Conectando ADB ao BlueStacks...
echo Se necessario, no BlueStacks ative: Configuracoes ^> Avancado ^> ADB.
set /a TENTATIVA=0
:TENTA_ADB
set /a TENTATIVA+=1
"%ADB%" connect 127.0.0.1:5555 >nul 2>&1
"%ADB%" devices 2>nul | find "5555" >nul
if not errorlevel 1 goto ADB_OK
if %TENTATIVA% GEQ 6 (
    echo [ERRO] Nao foi possivel conectar ao BlueStacks via ADB.
    exit /b 1
)
echo Tentativa %TENTATIVA%/6 - aguardando 5s...
timeout /t 5 /nobreak >nul
goto TENTA_ADB

:ADB_OK
echo BlueStacks conectado via ADB.

echo.
echo [3/4] Instalando %APK_NAME%...
"%ADB%" -s 127.0.0.1:5555 install -r "%APK%"
if errorlevel 1 (
    echo [ERRO] Falha na instalacao.
    exit /b 1
)

echo.
echo [4/4] Iniciando app...
"%ADB%" -s 127.0.0.1:5555 shell monkey -p %APP_PACKAGE_ABRACO% -c android.intent.category.LAUNCHER 1 >nul 2>&1
echo App iniciado.
exit /b 0

:BUILD_AAB_RAILWAY
call :CHECK_PATHS
if errorlevel 1 exit /b 1

set "GRADLE_FILE=%FLUTTER_DIR%\android\app\build.gradle.kts"
if not exist "%GRADLE_FILE%" (
    echo [ERRO] build.gradle.kts nao encontrado: %GRADLE_FILE%
    exit /b 1
)

echo.
echo ============================================
echo  Build AAB - Play Store - Backend Railway
echo ============================================
echo Backend: %DEPLOY_BACKEND_URL%
echo.

rem -- Le versionCode atual e incrementa via PowerShell
echo [1/4] Incrementando versionCode...
for /f "usebackq delims=" %%V in (`powershell -NoProfile -ExecutionPolicy Bypass -Command "$f = Get-Content '%GRADLE_FILE%' -Raw; if ($f -match 'versionCode\s*=\s*(\d+)') { $Matches[1] } else { '0' }"`) do set "OLD_CODE=%%V"
set /a NEW_CODE=%OLD_CODE%+1

rem -- Calcula novo versionName como 1.0.<NEW_CODE>
set "NEW_NAME=1.0.%NEW_CODE%"

echo   versionCode: %OLD_CODE% -^> %NEW_CODE%
echo   versionName: -^> %NEW_NAME%

powershell -NoProfile -ExecutionPolicy Bypass -Command "$f = Get-Content '%GRADLE_FILE%' -Raw; $f = $f -replace 'versionCode = \d+', 'versionCode = %NEW_CODE%'; $f = $f -replace 'versionName = [^\r\n]+', ('versionName = ' + [char]34 + '%NEW_NAME%' + [char]34); Set-Content '%GRADLE_FILE%' $f -NoNewline"
if errorlevel 1 (
    echo [ERRO] Falha ao atualizar versionCode/versionName.
    exit /b 1
)
echo Versao atualizada com sucesso.

echo.
echo [2/4] flutter pub get...
cd /d "%FLUTTER_DIR%"
call flutter pub get
if errorlevel 1 (
    echo [ERRO] flutter pub get falhou.
    exit /b 1
)

echo.
echo [3/4] Buildando AAB release...
call flutter build appbundle --release --dart-define=BACKEND_URL=%DEPLOY_BACKEND_URL% --dart-define=BACKEND_CONTEXT_PATH= --dart-define=WS_BACKEND_URL=wss://appacademia-production-be7e.up.railway.app/boletobancos
if errorlevel 1 (
    echo [ERRO] Build AAB falhou.
    exit /b 1
)

echo.
echo [4/4] Copiando AAB para o Desktop...
set "AAB_SRC=%FLUTTER_DIR%\build\app\outputs\bundle\release\app-release.aab"
set "AAB_DEST=%DESKTOP%\AppAcademia_%NEW_NAME%_%NEW_CODE%.aab"
copy /y "%AAB_SRC%" "%AAB_DEST%" >nul
if errorlevel 1 (
    echo [ERRO] Falha ao copiar AAB para o Desktop.
    exit /b 1
)

echo.
echo ============================================
echo  AAB gerado com sucesso!
echo ============================================
echo Arquivo : %AAB_DEST%
echo Versao  : %NEW_NAME% (versionCode %NEW_CODE%)
echo Backend : %DEPLOY_BACKEND_URL%
echo.
echo Faca upload deste AAB no Google Play Console.
exit /b 0

:START_FLUTTER_WEB_RAILWAY
echo.
echo ============================================
echo  Flutter (Chrome) apontando para Railway
echo ============================================
echo Backend deployado: %DEPLOY_BACKEND_URL%
echo.
if not exist "%FLUTTER_DIR%" (
    echo [ERRO] Pasta Flutter nao encontrada: %FLUTTER_DIR%
    exit /b 1
)
start "AppAcademia-Flutter-Railway" cmd /k "cd /d %FLUTTER_DIR% && flutter pub get && flutter run -d chrome --dart-define=BACKEND_URL=%DEPLOY_BACKEND_URL% --dart-define=BACKEND_CONTEXT_PATH= --dart-define=WS_BACKEND_URL=wss://appacademia-production-be7e.up.railway.app/boletobancos"
echo Flutter iniciando no Chrome apontando para Railway.
echo URL Railway: %DEPLOY_BACKEND_URL%
exit /b 0

:GIT_COMMIT_ALL
echo.
echo ============================================
echo  Commitar tudo nos repositorios
echo ============================================
echo.
set "DEFAULT_MSG=atualizacao geral"
set "MSG=%DEFAULT_MSG%"
set /p "MSG=Mensagem de commit (Enter para usar '%DEFAULT_MSG%'): "
if "%MSG%"=="" set "MSG=%DEFAULT_MSG%"
echo.
set "REPOS=%APP_ROOT%\AppAcademia %APP_ROOT%\task_manager_flutter %APP_ROOT%\task_manager_flutter_merged_final %APP_ROOT%\task_manager_AppAcademiaV003 %APP_ROOT%\task_manager_appDaniel %APP_ROOT%\entusiasta-tributario"
for %%R in (%REPOS%) do (
    if exist "%%R\.git" (
        echo ----------------------------------------
        echo Repositorio: %%~nxR
        echo ----------------------------------------
        cd /d "%%R"
        git checkout main 2>nul || git checkout master 2>nul
        set "HAS_CHANGES=0"
        for /f "tokens=*" %%C in ('git status --porcelain 2^>nul') do set "HAS_CHANGES=1"
        if "!HAS_CHANGES!"=="1" (
            git add -A
            git commit -m "%MSG%"
            if errorlevel 1 (
                echo [ERRO] Falha ao commitar %%~nxR
            ) else (
                git push origin main 2>nul || git push origin master 2>nul
                if errorlevel 1 (
                    echo [ERRO] Falha ao push %%~nxR
                ) else (
                    echo OK - commitado e pushado
                )
            )
        ) else (
            echo Nada para commitar
        )
        echo.
    )
)
cd /d "%APP_ROOT%"
echo ============================================
echo  Commit finalizado!
echo ============================================
exit /b 0

:GIT_PULL_ALL
echo.
echo ============================================
echo  Atualizando todos os repositorios
echo ============================================
echo.
set "REPOS=%APP_ROOT%\AppAcademia %APP_ROOT%\task_manager_flutter %APP_ROOT%\task_manager_flutter_merged_final %APP_ROOT%\task_manager_AppAcademiaV003 %APP_ROOT%\task_manager_appDaniel %APP_ROOT%\entusiasta-tributario"
for %%R in (%REPOS%) do (
    if exist "%%R\.git" (
        echo ----------------------------------------
        echo Repositorio: %%~nxR
        echo ----------------------------------------
        cd /d "%%R"
        git checkout main 2>nul || git checkout master 2>nul
        git pull --rebase --autostash
        if errorlevel 1 (
            echo [ATENCAO] Falha ao atualizar %%~nxR - pode haver conflitos.
        ) else (
            echo OK
        )
        echo.
    ) else (
        echo [AVISO] %%R nao e um repositorio git
    )
)
cd /d "%APP_ROOT%"
echo ============================================
echo  Todos os repositorios atualizados!
echo ============================================
exit /b 0

:RUN_ALL
call :KILL_APP
call :START_ALL_WITH_ANDROID
if errorlevel 1 exit /b 1
call :RUN_TESTS all
if errorlevel 1 exit /b 1
exit /b 0

:DETECT_HOST_IP
for /f "usebackq delims=" %%I in (`powershell -NoProfile -ExecutionPolicy Bypass -Command "$ip = Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '169.254*' -and $_.IPAddress -ne '127.0.0.1' -and $_.InterfaceAlias -notmatch 'vEthernet|VMware|VirtualBox|Tailscale|Loopback' } | Sort-Object InterfaceMetric | Select-Object -First 1 -ExpandProperty IPAddress; if (-not $ip) { $ip = Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '169.254*' -and $_.IPAddress -ne '127.0.0.1' } | Select-Object -First 1 -ExpandProperty IPAddress }; Write-Output $ip"`) do set "HOST_IP=%%I"
if not defined HOST_IP set "HOST_IP=127.0.0.1"
set "BACKEND_URL=http://127.0.0.1:%BACKEND_PORT%"
set "ANDROID_BACKEND_URL=http://%HOST_IP%:%BACKEND_PORT%"
set "ANDROID_WS_BACKEND_URL=ws://%HOST_IP%:%BACKEND_PORT%/boletobancos"
exit /b 0

:START_INSTAGRAM_API
echo.
echo ============================================
echo  Instagram API (Python local)
echo ============================================
echo.
set "IG_DIR=%APP_ROOT%\instagram_api"

if not exist "%IG_DIR%\server.py" (
    echo [ERRO] server.py nao encontrado em %IG_DIR%
    exit /b 1
)

REM Verificar se Python esta disponivel
where python >nul 2>&1
if errorlevel 1 (
    echo [ERRO] Python nao encontrado no PATH
    exit /b 1
)

REM Verificar/criar virtualenv com Python 3.12
if not exist "%IG_DIR%\venv" (
    echo Criando virtualenv com Python 3.12...
    py -3.12 -m venv "%IG_DIR%\venv"
)

REM Ativar venv e instalar dependencias
call "%IG_DIR%\venv\Scripts\activate.bat"
pip install -q -r "%IG_DIR%\requirements.txt"

echo Iniciando Instagram API na porta 8500...
set "IG_USERNAME=washingtonkirokiro"
set "IG_PASSWORD=123Mudar$$$"
echo.
start "Instagram-API" cmd /k "title Instagram API - Porta 8500 && cd /d %IG_DIR% && call venv\Scripts\activate.bat && python server.py"
echo Instagram API iniciado em http://localhost:8500
echo Endpoints: /health, /profile, /posts, /likers, /followers, /following
exit /b 0

:START_ADMIN_PANEL
echo.
echo ============================================
echo  App do Dono (Admin Panel) no Chrome
echo ============================================
echo.
call :START_BACKEND_ONLY
call :START_FLUTTER_WEB "AdminPanel" "%FLUTTER_ADMIN_DIR%" 8083
exit /b 0

:START_JARVIS
echo.
echo ============================================
echo  Jarvis (OpenJarvis local) - painel no navegador
echo ============================================
echo.
set "JARVIS_SRC=%LOCALAPPDATA%\OpenJarvis\src"
if not exist "%JARVIS_SRC%\pyproject.toml" set "JARVIS_SRC=%LOCALAPPDATA%\Packages\Claude_pzs8sxrjxfjjc\LocalCache\Local\OpenJarvis\src"
if not exist "%JARVIS_SRC%\pyproject.toml" (
    echo [ERRO] OpenJarvis nao encontrado em %JARVIS_SRC%
    exit /b 1
)
set "OLLAMA_EXE=%LOCALAPPDATA%\Programs\Ollama\ollama.exe"
if not exist "%OLLAMA_EXE%" (
    echo [ERRO] Ollama nao encontrado em %OLLAMA_EXE%
    exit /b 1
)
set "PATH=%USERPROFILE%\.local\bin;%USERPROFILE%\.cargo\bin;C:\Program Files\eSpeak NG;%PATH%"
set "npm_config_engine_strict=false"
where uv >nul 2>&1
if errorlevel 1 (
    echo [ERRO] uv nao encontrado no PATH ^(esperado em %USERPROFILE%\.local\bin^)
    exit /b 1
)
curl -s -f -o nul http://127.0.0.1:11434/api/tags
if errorlevel 1 (
    echo Iniciando Ollama...
    start "Ollama" /min "%OLLAMA_EXE%" serve
    timeout /t 6 /nobreak >nul
)
echo Iniciando Jarvis - a primeira subida demora ate 1 minuto...
start "Jarvis" /d "%JARVIS_SRC%" cmd /k "title Jarvis - painel http://127.0.0.1:5173 && uv run jarvis gui"
echo Painel: http://127.0.0.1:5173  API: http://127.0.0.1:8000
echo Para fechar, feche a janela "Jarvis".
exit /b 0

:START_V003_CUSTOM
call :CHECK_PATHS
if errorlevel 1 exit /b 1
if not exist "%FLUTTER_V003_DIR%" (
    echo [ERRO] Pasta nao encontrada: %FLUTTER_V003_DIR%
    exit /b 1
)

:MENU_V003_OPCOES
echo.
echo ============================================
echo  Meu Treino (V003) - Escolha de Ambiente
echo ============================================
echo  [1] Web (Chrome) - Backend Local (http://localhost:9001)
echo  [2] Web (Chrome) - Servidor Railway (Deploy)
echo  [3] Mobile (Android) - Backend Local (%ANDROID_BACKEND_URL%)
echo  [4] Mobile (Android) - Servidor Railway (Deploy)
echo  [0] Voltar ao Menu
echo ============================================
choice /c 12340 /n /m "Escolha: "
if "%ERRORLEVEL%"=="5" exit /b 0
if "%ERRORLEVEL%"=="4" goto V003_MOBILE_RAILWAY
if "%ERRORLEVEL%"=="3" goto V003_MOBILE_LOCAL
if "%ERRORLEVEL%"=="2" goto V003_WEB_RAILWAY
if "%ERRORLEVEL%"=="1" goto V003_WEB_LOCAL
exit /b 0

:V003_WEB_LOCAL
call :START_BACKEND_ONLY
if errorlevel 1 exit /b 1
start "AppAcademia-MeuTreinoV003-Web-Local" cmd /k "cd /d %FLUTTER_V003_DIR% && flutter pub get && flutter run -d chrome --web-port 8081 --dart-define=BACKEND_URL=%BACKEND_URL%"
echo Meu Treino V003 iniciando no Chrome (porta 8081) apontando para backend local.
exit /b 0

:V003_WEB_RAILWAY
start "AppAcademia-MeuTreinoV003-Web-Railway" cmd /k "cd /d %FLUTTER_V003_DIR% && flutter pub get && flutter run -d chrome --web-port 8081 --dart-define=BACKEND_URL=%DEPLOY_BACKEND_URL% --dart-define=BACKEND_CONTEXT_PATH= --dart-define=WS_BACKEND_URL=wss://appacademia-production-be7e.up.railway.app/boletobancos"
echo Meu Treino V003 iniciando no Chrome (porta 8081) apontando para Railway.
exit /b 0

:V003_MOBILE_LOCAL
call :START_BACKEND_ONLY
if errorlevel 1 exit /b 1
call :DETECT_HOST_IP
call :ENSURE_BLUESTACKS_ADB preservar
if errorlevel 1 exit /b 1
call :BUILD_ANDROID_PROJECT_LOCAL "Meu Treino V003" "%FLUTTER_V003_DIR%" "MeuTreinoV003" "%APP_PACKAGE_MEU_TREINO%" preservar
exit /b %ERRORLEVEL%

:V003_MOBILE_RAILWAY
set "BUILD_BACKEND_URL=%DEPLOY_BACKEND_URL%"
set "BUILD_WS_URL=wss://appacademia-production-be7e.up.railway.app/boletobancos"
call :ENSURE_BLUESTACKS_ADB preservar
if errorlevel 1 exit /b 1
call :BUILD_ANDROID_PROJECT_DEPLOY "Meu Treino V003" "%FLUTTER_V003_DIR%" "MeuTreinoV003" "%APP_PACKAGE_MEU_TREINO%" preservar
exit /b %ERRORLEVEL%
exit /b 0

