# 面试仓库（从 AshlandFarm 迁出）

> 本目录是从 `AshlandFarm/Docs/10_作品集与面试` 整体迁出的求职材料，准备上传到独立仓库。

## 结构

```
作品集/                11 份（作品集总纲、Demo、代码速览等）
作品集与面试/           13 份（简历条目、面试问答准备、引擎基础等）
ue-面试/               9 份（真题答案 2742 行、专项题答案 2473 行等）
```

## 上传到 GitHub（建议仓库：`UE5-Gameplay-Interview-Guide`）

### 方式一：网页上传（最简单）

1. 打开 https://github.com/zbioii/UE5-Gameplay-Interview-Guide
2. Add file → Upload files
3. 把本目录里的内容拖进去（保持目录结构）
4. Commit

### 方式二：本地 git（如果 git 能连）

```powershell
cd F:\MyProject\UE5.4\AshlandFarm\_面试仓库
git init
git add .
git commit -m "从 AshlandFarm 迁入求职材料"
git remote add origin https://github.com/zbioii/UE5-Gameplay-Interview-Guide.git
git push -u origin main
```

## 待整理项（迁出时保留原样，未合并）

- [ ] 10 份 Demo 文档有重叠，建议合并为 `Demo制作手册.md`
- [ ] `06-真题答案.md`（2742 行）与 `08-项目专项题-答案.md`（2473 行）建议按主题拆分
- [ ] `投资Demo` 两份属于商业材料，建议不进公开仓库
