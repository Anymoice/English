#!/usr/bin/env python3
"""
Mac 本地真题 PDF 转 English 标准句子级 JSON 半自动制题脚本
用法:
  pip install pdfplumber google-genai
  GEMINI_API_KEY=... python3 Tools/pdf_to_english_json.py input_passage.pdf --id cam18_t1_p1 --source IELTS
"""
import argparse
import json
from pathlib import Path
import pdfplumber

SCHEMA_PROMPT = """
请将以下英语阅读真题原始文本清洗并转换为严格的 JSON（符合 English App 的 ArticleDocument 规范）：
1. 按原文自然段拆分为 paragraphs，保留段落字母 label（如 A/B/C，无则为 null），并为每段提供准确流畅的中文参考译文 translation。
2. 将每段拆分为 sentences 数组，赋予连续唯一 id（格式 p1_s1, p1_s2...）。
3. 提取所有题目归入 questionGroups（type 取值: tfng / single_choice / gap_fill / matching / multi_select）。
4. 每道子题必须标注原文定位证据句 ID 列表 evidenceSentenceIds（如 ["p2_s1"]）、题干与原文的同义替换数组 paraphrases（[{"questionPhrase": "...", "passagePhrase": "..."}]）以及简明中文解析 explanation。
"""


def extract_pdf_text(pdf_path: Path) -> str:
    pages = []
    with pdfplumber.open(pdf_path) as pdf:
        for idx, page in enumerate(pdf.pages, start=1):
            txt = page.extract_text() or ""
            pages.append(f"--- PAGE {idx} ---\n{txt}")
    return "\n\n".join(pages)


def main() -> None:
    parser = argparse.ArgumentParser(description="Convert local exam PDF to English ArticleDocument JSON.")
    parser.add_argument("pdf", type=Path, help="Path to local IELTS / CET / Kaoyan PDF")
    parser.add_argument("--id", required=True, help="Unique document ID, e.g. cam18_t1_p1")
    parser.add_argument("--source", default="IELTS", choices=["IELTS", "CET-4/6", "考研英语", "CGTN 外刊"])
    parser.add_argument("--out", type=Path, default=None, help="Output JSON path")
    args = parser.parse_args()

    raw_text = extract_pdf_text(args.pdf)
    out_path = args.out or Path(f"EnglishApp/Resources/SampleBundles/{args.id}.json")

    try:
        from google import genai
        client = genai.Client()
        resp = client.models.generate_content(
            model="gemini-2.5-pro",
            contents=f"{SCHEMA_PROMPT}\n\ndocument_id={args.id}, sourceType={args.source}\n\nRAW TEXT:\n{raw_text}",
            config={"response_mime_type": "application/json"},
        )
        parsed = json.loads(resp.text)
        out_path.write_text(json.dumps(parsed, ensure_ascii=False, indent=2), encoding="utf-8")
        print(f"[OK] Generated structured bundle -> {out_path}")
    except Exception as exc:
        raw_dump = args.pdf.with_suffix(".extracted.txt")
        raw_dump.write_text(raw_text, encoding="utf-8")
        print(f"[INFO] Extracted clean PDF text to {raw_dump} ({exc})")


if __name__ == "__main__":
    main()
