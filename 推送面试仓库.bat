@echo off
chcp 65001 >nul
title 推送面试仓库到 GitHub（zbioii/UE5-Gameplay-Interview-Guide）
cd /d "%~dp0"

echo ============================================
echo   1/6  初始化仓库
echo ============================================
if not exist ".git" (
    git init || goto fail
    git branch -M main
)

echo ============================================
echo   2/6  添加文件
echo ============================================
git add -A || goto fail

echo ============================================
echo   3/6  提交
echo ============================================
git commit -m "从 AshlandFarm 迁入求职材料：作品集 / Demo / 面试题 / 学习笔记" || echo [提示] 没有新变更可提交

echo ============================================
echo   4/6  设置远端
echo ============================================
git remote remove origin 2>nul
git remote add origin https://github.com/zbioii/UE5-Gameplay-Interview-Guide.git || goto fail

echo ============================================
echo   5/6  推送
echo ============================================
git push -u origin main
if errorlevel 1 (
    echo [提示] 直接 push 失败，尝试先拉取远端再推
    git pull --rebase origin main
    git push -u origin main || goto fail
)

echo ============================================
echo   [OK] 推送完成
echo ============================================
echo 打开：https://github.com/zbioii/UE5-Gameplay-Interview-Guide
pause
exit /b 0

:fail
echo.
echo ============================================
echo   [失败] 常见原因
echo ============================================
echo 1) 没登录 GitHub（首次会弹窗，用浏览器授权）
echo 2) 仓库已有初始提交（README/Gitignore），先关掉本窗口
echo    然后在 _面试仓库 目录执行：git pull --rebase origin main
echo 3) 网络不通（检查代理/梯子）
pause
exit /b 1