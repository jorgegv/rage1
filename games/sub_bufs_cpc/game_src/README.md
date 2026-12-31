# Game functions

sub_bufs_cpc is the SUB test game of the CPC (#364, #427): the game of
games/sub_bufs_48 with CPC SUBs.  Its base build is for the CPC 464
(`make build-sub_bufs_cpc`, SUB `codebuf` here); its `cpc6128/` overlay
is the CPC 6128 build (`make build-sub_bufs_cpc-cpc6128`), which runs
SUBs at the edges of what a 6128 SUB may use (doc/design/SINGLE-USE-BLOBS.md).
