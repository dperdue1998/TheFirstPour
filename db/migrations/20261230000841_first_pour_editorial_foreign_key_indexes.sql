CREATE INDEX approvals_approved_by_idx ON fp_editorial.approvals(approved_by);
CREATE INDEX releases_published_by_idx ON fp_editorial.releases(published_by);
CREATE INDEX revision_sources_source_id_idx ON fp_editorial.revision_sources(source_id);
