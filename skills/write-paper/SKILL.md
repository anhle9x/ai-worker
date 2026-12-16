---
name: write-paper
description: "Write a journal article or a conference paper from the author's own research notes and results: an outline first, references that were each found in a bibliographic source, every number traced to the results record, and a review loop that keeps a revision only when it is not worse. Use when the user types /write-paper, asks to write, draft or revise a scientific paper, a journal article, a conference paper or a manuscript, or needs a publication for a degree requirement such as a PhD. Not for a specification (use write-spec), a patent application (use write-patent), or a short explanation in the chat. Viết bài báo tạp chí hoặc bài hội nghị từ ghi chú và kết quả nghiên cứu của chính tác giả: dàn ý trước, tài liệu tham khảo nào cũng đã tra ra ở kho thư mục, con số nào cũng dò được về hồ sơ kết quả, và một vòng phản biện chỉ giữ bản sửa khi nó không tệ hơn. Dùng khi người dùng gõ /write-paper, nhờ viết, soạn hay sửa bài báo khoa học, bài tạp chí, bài hội nghị, bản thảo, hoặc cần công bố để đủ điều kiện đầu vào, đầu ra tiến sĩ. Không dùng cho đặc tả (dùng write-spec), đơn sáng chế (dùng write-patent), hay một lời giải thích ngắn trong cuộc trò chuyện."
---

# Write a paper

Answer the user in their language. Write the paper in the language the target journal or conference asks for.

Purpose: turn research the author has already done into a manuscript a reviewer can check. This skill writes up; it does not do the research. The author stays responsible for every sentence, so the draft must make checking easy: each number points at its source, each reference is real, and what is missing is listed, not smoothed over.

## 1. Gather what the paper stands on

Ask for what is missing, one question at a time. Do not start without the first two.

- **The idea notes:** the problem, what is new, the method. Rough notes are fine.
- **The results record:** one file or folder with the data, tables, measurements and what each experiment showed. From here on this is the only source of numbers. If results are spread over several places, first gather them into `paper/results.md`, each with where it came from, and have the author confirm it.
- **The target:** which journal or conference, and its author guidelines or template (a link or a file). Read them now: structure, length or page limit, reference style, anonymity for double-blind review, the deadline.
- **The requirement, when there is one:** a paper written for a degree, a grant or a promotion must meet a rule: which journal lists count, how many points, the author's position in the author list, the date. Ask the author for the rule's text from their school or funder. Never state such a rule, a journal's indexing or its points from memory.

**When there are no results yet**, stop here. Write in `paper/results.md` what the material does hold, keeping measured results apart from design values, and list the measurements the paper would need, each with the claim it would prove. Do not outline or draft around results that do not exist.

**When the results still have to be computed** (simulations, optimisation runs, data analysis), this skill does not run them, but say once where they can be run. Small and medium runs: in this session, on the author's machine. Heavy runs, or work that must be reproducible on a cluster or GPUs: Anthropic's Claude Science, a beta "AI workbench" for computational research launched 30 June 2026 (builds environments, manages compute from a laptop to a cluster, keeps each figure with the code that made it; macOS and Linux; Pro, Max, Team and Enterprise plans; discounted seats for academic and nonprofit labs). Those details come from launch coverage and were not checked on the product page (noted 15/12/2026): open claude.com/docs/claude-science before relying on them. Data the author may not release stays under the same rules there as here.

**Does the target fit?** Open the journal's own page and the page of the index or list the requirement names, and check the journal is there today. Tell the author what you opened and what you could not check. Say so when a journal shows signs of a predatory publisher: acceptance promised in days, fees asked before review, an index claim its index does not confirm.

**Could this be patented?** If the work holds an invention the author may want to protect, say once that publishing first can destroy the right to a patent, and point to `write-patent` before anything is submitted.

## 2. Outline before prose

Write `paper/outline.md` and show it to the author before drafting:

- **Claims:** the two to four things the paper claims, each with the result in the record that supports it. A claim with no result behind it is cut or reworded. Do not claim more generality than the experiments cover.
- **Sections:** follow the target's structure. For each section, the points it makes, and for each point where it comes from: a line of the idea notes or an entry of the results record. Write "formalise the loss in notes section 3", not "describe the method".
- **Figures and tables:** each one with the claim it proves and the entries of the record it draws on.
- **Reference needs:** for the introduction, the works that set the problem and its importance, and surveys; for related work, two to four groups of competing approaches, with what each cannot do and how this work answers it; and one reference for every dataset, method, metric and tool the paper relies on.

Wait for the author's yes or changes.

## 3. References: only what was found

For each reference need, search, then verify each candidate in a bibliographic source before it may be used: Crossref, Semantic Scholar, the DOI page, or the publisher's page.

- Keep it only when the source returns it: the title matches, and the authors, year and venue are read from the source, not from memory. Not found means dropped, however certain it seems.
- Record it in `paper/references.md` (or `references.bib` for LaTeX) with a key, the full entry, the DOI or link, and one line on what the work shows, taken from its abstract or text. Mark "abstract only" when the full text was not read.
- This file is the **allowed list**. Nothing outside it is cited.

Search by topic and by title. Never paste the unpublished manuscript, its data or its new idea into a search box or an outside service.

## 4. Draft

Write section by section from the approved outline.

- **Numbers:** every figure in the text and tables is copied from the results record, with the same precision. A result the outline needs but the record lacks is written as `[MISSING: what is needed]` and added to the open items. Never fill it in.
- **Citations:** only keys from the allowed list. Say about a work only what its recorded line supports. Do not write that this work beats another unless that comparison is in the results record; otherwise describe the other work as related or concurrent.
- **Figures:** describe what the figure shows, not what it was hoped to show.
- **Limitations:** write them plainly, in the place the target expects. A reviewer trusts a paper that states its limits.
- **Form:** the target's structure, length and reference style. LaTeX when the target gives a LaTeX template, keeping its preamble as it is; otherwise Markdown, converted to Word with the tool the author has. For double-blind review, no names, affiliations, acknowledgements or self-identifying phrases.

## 5. Review, and keep a revision only when it is not worse

1. **Review.** Give the manuscript, and nothing else of this conversation, to a fresh reviewer: a subagent when the tool has them, otherwise a separate pass that reads only the manuscript and the target's review criteria. The reviewer returns strengths, weaknesses, questions for the authors, a score from 1 to 4 for each of soundness, clarity, contribution and presentation, an overall score from 1 to 10, and the points it is not sure of.
2. **Outside reviewers, when there are any and the author allows it.** A reviewer built on another model misses different things than one built on the same model as the writer. Use them only when all of these hold:
   - The session has the helper tools `ask_chatgpt` or `ask_gemini` (from AI Worker, or an `ai-workers` MCP server). Without them, go on with the reviewer of item 1 alone and say so in the log.
   - Before the first round, the author said yes to a question that names who receives the manuscript: ChatGPT sends it to OpenAI, Gemini to Google. Ask once; a yes covers this paper's review rounds only.
   - The manuscript holds no data an employer, a partner or a participant has not released, and no result that could still be patented and is not yet filed (point to `write-patent`). When unsure, ask; when the author is unsure, do not send.

   Send each one the manuscript text pasted into the prompt, never a file path, after removing names, affiliations, acknowledgements and grant numbers. Give it the target's review criteria and the same answer format as item 1, and tell it to change nothing and run no command. Use `level: "ky"`.
   - **ChatGPT, on soundness:** whether each claim follows from the tables and figures, the method and its equations, the statistics, missing baselines or ablations.
   - **Gemini, on positioning, with a web search:** known related work the paper misses, and whether the claim of novelty holds. Any work it names is only a lead: it goes through section 3 before it may be cited, and one not found there is dropped.

   A helper that fails or times out is left out of that round; say so in the log.
3. **Revise.** Answer each weakness and question inside the paper, where a reader would look for it. A request that needs a new experiment, new data or a claim the record does not support is not answered by rewording: add it to the open items for the author. When reviewers disagree on a point that matters, write both views for the author and say which you followed and why; do not average the disagreement away.
4. **Review the revision** with the same instructions: a fresh subagent, and the same outside reviewers.
5. **Decide.** Take the mean of each score over the reviewers who scored both versions. Keep the revision when the mean overall score rose, or stayed the same with the four other means gaining at least as much as they lost. Otherwise go back to the version before and stop.

At most three rounds, so each outside reviewer is asked at most four times for one paper. Write each round in `paper/review-log.md`: who reviewed, each reviewer's scores before and after, what was changed, kept or reverted. These scores are models' opinions and say nothing about acceptance; tell the author so.

## 6. Final check

- Every number in the manuscript against the results record, one by one.
- Every citation key against the allowed list; every entry of the list that is not cited is removed from the bibliography.
- The target's guidelines as a checklist: length, structure, reference style, anonymity, required statements.
- LaTeX compiles when a LaTeX tool is on the machine; say when it was not compiled.

## 7. Report

In a few lines: the files written; the open items the author must settle (missing results, requests that need new work); what was not verified; and the review log's outcome. Remind the author to read the target's policy on the use of AI tools and to disclose as it asks. Never submit anything: the author submits.

## Never

- Never invent a result, a number, a reference, an author, an affiliation or an experiment.
- Never hide a limitation or reword a missing experiment into an existing one to please the reviewer.
- Never state a journal's indexing, ranking or points, or a degree rule, without having opened its source in this session.
- Never send the unpublished manuscript or its data to an outside service, except to the outside reviewers of section 5 on the author's yes, as that section says.
- Never put anyone on or off the author list; that is the authors' decision.

## Source

The staged flow (an outline, verified references, sections drawn from the results record, then a review loop that accepts a revision only when the score does not fall) follows google-research/paper-orchestra (Apache License 2.0), described in "PaperOrchestra: A Multi-Agent Framework for Automated AI Research Paper Writing", arXiv:2604.05018. This skill was written for this project and copies none of its code or prompts. It differs on purpose: it states limitations, lists a reviewer's requests for new work as open items for the author, runs in the assistant's own session with no key of its own, and asks other models only as optional reviewers, on the author's yes.
