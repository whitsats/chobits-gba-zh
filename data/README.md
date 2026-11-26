# 数据目录

本目录保存与平台无关的译名和译稿。当前仅初始化，尚无译文。

- **译名**：唯一来源为父项目 `../../data/glossary.tsv`（东立爱藏版核对）。GBA 文本核对后，本作差异写入 `glossary-gba.tsv`，不复制父表。
- **译稿**：待阶段 1 确定稳定槽位 id 后写入 `translation.jsonl`，字段与父项目保持一致：

  ```json
  {"id": "AOCJ:<start>-<end>", "source_sha256": "...", "zh_hans": "...", "gba_short": null, "translation_status": "draft_review_pending"}
  ```

  `gba_short` 为受槽位宽度限制时的短写；构建器优先使用它，为空时使用 `zh_hans`。
