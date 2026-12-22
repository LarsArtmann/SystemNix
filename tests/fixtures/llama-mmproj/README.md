# Projector fixtures

One directory per shape of a model tree, for the two store scripts that find
a model's multimodal projector (`lib/llama-mmproj.nix`) and for the
post-deploy battery's copy of the finder (`scripts/lib/llama-chat-catalogue.sh`).
Every `.gguf` here is a text file whose first four bytes are the GGUF magic
and nothing else; the scripts read no more of a projector. They are pinned by
`checks.llama-mmproj` (`tests/test-llama-mmproj.nix`) and
`checks.llama-chat-catalogue-selftest`.

| directory   | holds                                                     | the projector the scripts mount                 |
| ----------- | --------------------------------------------------------- | ----------------------------------------------- |
| `qwen-like` | a split model and `mmproj-Model-F16.gguf`                 | that file (a name no rule derives)              |
| `split`     | a model and a projector split in two shards               | the first shard                                 |
| `jan`       | a model and `mmproj.gguf`                                 | that file (the Jan layout)                      |
| `symlink`   | a model and a link to `../jan/mmproj.gguf`                | the link (the path the model's directory names) |
| `plain`     | a model                                                   | none                                            |
| `dir`       | a model and a DIRECTORY named `mmproj.gguf`               | none                                            |
| `not-gguf`  | a model and a file named `mmproj.gguf` that is not a GGUF | none, with a line on stderr                     |
| `two`       | a model and two projectors                                | an error: more than one projector               |
