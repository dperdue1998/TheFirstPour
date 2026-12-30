# Development status
- Editorial data contract and staging schema verified. Initial database SQL smoke test succeeded and test rows rolled back. Source registry names seeded privately, endpoints inactive.
- Founder Desk staging prototype passed browser review/approve/test-release/archive checks; no live writes.
- Founder read gate deployed; unauthorized session denied and direct table grants absent. Real login and successful read not tested because no authenticated founder is enrolled.
- Next: invite founder through Supabase Auth, confirm verified identity, enroll MFA, verify authenticated overview, build real draft and approval operations, then test full staging release. Connect live reader only after controlled testing and explicit review.
- Backups, research scheduling, live publishing and subscriber delivery are not configured.
