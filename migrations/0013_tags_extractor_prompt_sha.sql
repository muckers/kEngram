-- Tagger prompt provenance: a short content hash of the prompt (system prompt
-- + user-message template) that produced a thought's tags. Complements
-- tags_extractor_version, which an operator bumps by hand; the hash changes
-- whenever the prompt text does, so a forgotten bump is still visible and
-- `kengram tag --rerun` can find tags written under a different prompt.
-- NULL for rows tagged before this migration and for prompt-less taggers
-- (the HTTP sidecar); --rerun never selects a row on a NULL hash alone.

ALTER TABLE thoughts ADD COLUMN tags_extractor_prompt_sha TEXT;
