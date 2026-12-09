#!/bin/sh
set -eu
set -f

# The starter scripts use this default path.
model_dir=${MODEL_DIR:-/home/user/aimodels}

# One group per starter, including the PolyStrata wrappers for run-polystrata.sh.
starters='audio|audiocpp.sh
cybertiel|llama-cybertiel.sh
fim|llama-fim.sh
image|sd-qwen-21-image.sh
turbo|sd-qwen-21-image-turb.sh
strata-cybertiel|strata-cybertiel-ud-q4_k_xl.sh
sq-10|strata-inkling-sq-10.sh
sq-15|strata-inkling-sq-15.sh
sqv2-20|strata-inkling-sqv2-20.sh
inkling-q4|strata-inkling-ud-q4_k_xl.sh
inkling-q8|strata-inkling-ud-q8_k_xl.sh
gyro|strata-qwen38-gyro-s.sh
tiel|strata-tiel-ud-q4_k_xl.sh
qwen4|strata-qwen4-35b-a3b.sh
poly-qwen4|run-polystrata.sh'

# One row per local file. Shared files list all the groups that need them.
# Groups | HF repo | revision | remote path | local path | bytes | SHA-256
manifest='
audio|audio-cpp/audio.cpp-gguf|260c7cdefe0c7508190235869deae079782dd5e4|PocketTTS-GGUF/english/pocket-tts-english-q8_0.gguf|tts/PocketTTS-GGUF/english/pocket-tts-english-q8_0.gguf|127867968|3f71cf6a51f93c2f2e554e98970a3f49fb9a98d0c64bed5a815e65be3d2ff588
audio|audio-cpp/audio.cpp-gguf|260c7cdefe0c7508190235869deae079782dd5e4|PocketTTS-GGUF/english/embeddings/alba.safetensors|tts/PocketTTS-GGUF/english/embeddings/alba.safetensors|6194424|69c32db63ca56843d994f81f343f62e0bf2d73f7e4c9bc73e44bb1110b1d8845
audio|audio-cpp/audio.cpp-gguf|260c7cdefe0c7508190235869deae079782dd5e4|PocketTTS-GGUF/english/embeddings/jane.safetensors|tts/PocketTTS-GGUF/english/embeddings/jane.safetensors|7374072|37386227ca8ec5bf1b8e516c13d132ce5ff5437a304fe90129a1c62f41d9a008
audio|audio-cpp/audio.cpp-gguf|260c7cdefe0c7508190235869deae079782dd5e4|PocketTTS-GGUF/french/pocket-tts-french-q8_0.gguf|tts/PocketTTS-GGUF/french/pocket-tts-french-q8_0.gguf|128117408|ae7e6d536c20245d216a7ec9404124cf67f913380bf41a6380c55d6ca9dbaef5
audio|audio-cpp/audio.cpp-gguf|260c7cdefe0c7508190235869deae079782dd5e4|PocketTTS-GGUF/french/embeddings/cosette.safetensors|tts/PocketTTS-GGUF/french/embeddings/cosette.safetensors|6244152|e3c3d60c8c494592f03b2e9b1e963a90b6953229b78d6f6889898066129ebc89
audio|audio-cpp/audio.cpp-gguf|260c7cdefe0c7508190235869deae079782dd5e4|PocketTTS-GGUF/french/embeddings/estelle.safetensors|tts/PocketTTS-GGUF/french/embeddings/estelle.safetensors|7571256|d9efd55657f74ba9483caec23f9fd1d155e121b058feef86af3760d54ea8aa15
audio|audio-cpp/audio.cpp-gguf|260c7cdefe0c7508190235869deae079782dd5e4|PocketTTS-GGUF/german/pocket-tts-german-q8_0.gguf|tts/PocketTTS-GGUF/german/pocket-tts-german-q8_0.gguf|127868448|d99a966c42026dbe119863ad8a8c96ddd3c8d2e800dfe2ab75a0caa579293268
audio|audio-cpp/audio.cpp-gguf|260c7cdefe0c7508190235869deae079782dd5e4|PocketTTS-GGUF/german/embeddings/juergen.safetensors|tts/PocketTTS-GGUF/german/embeddings/juergen.safetensors|6243576|826efa0f02676cb34743e329ff3042f406b9aa05e6110e7ce9a342e289e5f29c
audio|audio-cpp/audio.cpp-gguf|260c7cdefe0c7508190235869deae079782dd5e4|Nemotron-3.5-ASR-Streaming-0.6B-GGUF/nemotron-3.5-asr-streaming-0.6b-q8_0.gguf|stt/nemotron-3.5-asr-streaming-0.6b-q8_0.gguf|930625888|c58b62c1bdd6c5d7b14b08126c5bd16c1289fee6e0d6ac0761dbd3aa6d714935
cybertiel fim strata-cybertiel|peculiar-ragdoll/Cyber-Tiel-Coder-35B-A3B-GGUF-MTP|04b28a94b55965c0124c87c4096e141017116338|Cyber-Tiel-Coder-35B-A3B-MTP-UD-Q4_K_XL.gguf|llms/Cyber-Tiel-Coder-35B-A3B-MTP-UD-Q4_K_XL.gguf|22749880640|0bbcf3cc9be4c976bad20e641baf629dad9c178d39ebdc9cd72129179943c06a
tiel cybertiel fim strata-cybertiel|peculiar-ragdoll/Cyber-Tiel-Coder-35B-A3B-GGUF-MTP|04b28a94b55965c0124c87c4096e141017116338|mmproj-BF16.gguf|llms/mmproj-BF16.gguf|902822016|d9ce31026d1cb1f3f8d5152e2e2a014d9d2b302b6c93a7dc07bb0a0487f52837
tiel|peculiar-ragdoll/Tiel-Coder-35B-A3B-GGUF-MTP|bb5f3f441849fc24c2d9037c310bc995404bfa0c|Tiel-Coder-35B-A3B-MTP-UD-Q4_K_XL.gguf|llms/Tiel-Coder-35B-A3B-MTP-UD-Q4_K_XL.gguf|22749880160|54f46c4ce544c225122b0f066c2336f10404be7bc53b0cc94d1dbbc5e826bdc1
fim|unsloth/Qwen3.5-2B-GGUF|f6d5376be1edb4d416d56da11e5397a961aca8ae|Qwen3.5-2B-IQ4_XS.gguf|llms/Qwen3.5-2B-IQ4_XS.gguf|1172996352|3639f34b5ca22aa1c51f3616566eae8c355111554f6924ad97ee2652ed11c1cd
fim|unsloth/Qwen3.5-2B-GGUF|f6d5376be1edb4d416d56da11e5397a961aca8ae|mmproj-BF16.gguf|llms/Qwen3.5-2B-mmproj-BF16.gguf|671372992|f17196c0d8fc756bc65be60075bd4a359917eee8a438505639511727c585d3c2
fim|ggml-org/Qwen2.5-Coder-1.5B-Q8_0-GGUF|8be1b8a895a84beea772817caaa71eba6b6e0d07|qwen2.5-coder-1.5b-q8_0.gguf|llms/qwen2.5-coder-1.5b-q8_0.gguf|1646573056|29871c94d15727a6e243f79a37113d4ae625a6215b5e800bf41a23af2da32832
inkling-q4|unsloth/Inkling-2-Mini-GGUF|8078d149286eec7193795413b9e0643da6d11fa1|Mainline_Support/Inkling-2-Mini-UD-Q4_K_XL.gguf_file|llms/Inkling-2-Mini-UD-Q4_K_XL.gguf|17629760736|e64276656f072e9b2197a61723667cbdb71da66a716ffd966e572c21088f3cd3
inkling-q8|unsloth/Inkling-2-Mini-GGUF|8078d149286eec7193795413b9e0643da6d11fa1|Mainline_Support/Inkling-2-Mini-UD-Q8_K_XL.gguf_file|llms/Inkling-2-Mini-UD-Q8_K_XL.gguf|22867452896|2da51788d43a17e1f033bec420fa83ba9cb87ac1f0130dc9135a4d2ed2678b68
inkling-q4 inkling-q8|unsloth/Inkling-2-Mini-GGUF|8078d149286eec7193795413b9e0643da6d11fa1|mmproj-BF16.gguf|llms/inkling-2-mini-mmproj-BF16.gguf|641805760|2c165c78790e78a3f45a2d1e9e931083e52ee69d45ff2a0dc9c281fdf1a666e7
sq-10|strata-engine/Inkling-2-Mini-Strata|2d2d96e287c94b6619d52990f77a577ad4b406b3|Inkling-2-Mini-SQ-10.strata|llms/Inkling-2-Mini-SQ-10.strata|10471526400|ac4d452ad03e4930abd9d46f9c5eec22b2f75a1da45a1e49bd24ccd58b065934
sq-15|strata-engine/Inkling-2-Mini-Strata|2d2d96e287c94b6619d52990f77a577ad4b406b3|Inkling-2-Mini-SQ-15.strata|llms/Inkling-2-Mini-SQ-15.strata|14348316672|2ea32eed533afba257e2cbee7b073dc2c3da80fe55d1d2d794779b5498e30737
sqv2-20|strata-engine/Inkling-2-Mini-Strata|16b217027a71557df34e8ebcf449e3ffafd6c9aa|Inkling-2-Mini-SQv2-20.strata|llms/Inkling-2-Mini-SQv2-20.strata|19374768128|429671f8eb5b50e593856e6eb82ebb7da9d1f07e99b553438b196f72cc86a6d6
sq-10 sq-15 sqv2-20|strata-engine/Inkling-2-Mini-Strata|5623ceb47d7a01db827460ce1c23e7818a75661b|Inkling-2-Mini-Vision-v2.strata|llms/Inkling-2-Mini-Vision-v2.strata|636551168|34a176505276729b58744fc9ee40a5005bbff9a590d8e1f7dbe82baf33ef07d5
sq-10 sq-15 sqv2-20|strata-engine/Inkling-2-Mini-Strata|0dfe4c3de774cc20a647d1d9f72c74873dd9c508|tokenizer.json|Strata-data/packs/inkling-sqv2-20/tokenizer.hf.json|26178678|7f332727f9a3f093dd452a39cc978e6757627e5dad1b0673aa4e75174f236dd6
sq-10 sq-15 sqv2-20|strata-engine/Inkling-2-Mini-Strata|75446fe76e7e5a3353415cf8ff3c97073ada130f|chat_template.jinja|Strata-data/packs/inkling-sqv2-20/chat_template.jinja|6868|53a9035f3255945704b5857657cfb00c1165090c0641c4f782a0cbf268cc16dc
gyro|agentionai/Qwen3.8-Flash-Next-Gyro-GGUF|1ada08422e404aca51ab9df665f089f34c419c6b|Qwen3.8-Flash-Next-Gyro-S-TQ1_0.gguf|llms/Qwen3.8-Flash-Next-Gyro-S-TQ1_0.gguf|58487015808|c6ea1b08ca312f99095b27588ba35976b53f948268e7f91e7761926aa01d9c87
gyro|ISTA-DASLab/Qwen3.8-Flash-Next-GSQ-RCO-GGUF|ed59f92082b1e93c0e96d60a8b11aab089b52f09|mmproj-Qwen3.8-Flash-Next-BF16.gguf|llms/mmproj-Qwen3.8-Flash-Next-BF16.gguf|907543008|b1a82259702816a5330d7bd7607cd9676b11780e79ff7348c21103ff3ce49bd0
qwen4|unsloth/Qwen4-35B-A3B-GGUF|85a51187d937d87d799be9a10fa30732ee31432c|MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf|llms/mtp-Qwen4-35B-A3B-Q8_0.gguf|2006805984|397b01d27efe1fc0f3f53bafb33f9d4f065cb1c22d7e4b5d042823e03b571f89
qwen4|unsloth/Qwen4-35B-A3B-GGUF|85a51187d937d87d799be9a10fa30732ee31432c|UD-Q4_K_M/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf|llms/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf|23664328800|e726deb276e49404c7f4c9f9b095755f658504fc7a2debd81c23f50be45f7d76
qwen4|unsloth/Qwen4-35B-A3B-GGUF|85a51187d937d87d799be9a10fa30732ee31432c|UD-Q4_K_M/Qwen4-35B-A3B-UD-Q4_K_M-00002-of-00002.gguf|llms/Qwen4-35B-A3B-UD-Q4_K_M-00002-of-00002.gguf|11520258240|419b93856e79a6f2338160d98d3b6b75042c57786af92c3010405b7b808dc4b4
qwen4 poly-qwen4|unsloth/Qwen4-35B-A3B-GGUF|742bc191ff171a5678cc369d5d82436612426e23|mmproj-BF16.gguf|llms/Qwen4-35B-A3B-mmproj-BF16.gguf|902822144|db3ccef727493272bd338ca87a3e186caaf5fe442118de1c561f7e07ac15a70e
poly-qwen4|unsloth/Qwen4-35B-A3B-GGUF|742bc191ff171a5678cc369d5d82436612426e23|UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf|llms/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf|24719106144|c70ce391c1a6bb464837e52c5c5648292cb48b7ab38fb01b2238ed0676b97cb8
poly-qwen4|unsloth/Qwen4-35B-A3B-GGUF|742bc191ff171a5678cc369d5d82436612426e23|UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf|llms/Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf|11520258240|419b93856e79a6f2338160d98d3b6b75042c57786af92c3010405b7b808dc4b4
image|leejet/Qwen-Image-2.1-GGUF|0bca76da6edd8a18211e9717454615c1bbaaf6ed|qwen_image_2.1-Q4_K.gguf|diffusion_models/qwen_image_2.1-Q4_K.gguf|4197494816|29f9c83c249ff0292fb2943fceddfa2319b446601866c82a4f8be062abea72c2
turbo|unsloth/Qwen-Image-2.1-Turbo-GGUF|bd53e520a64472adaff780da0b2f2d7eb1605e30|qwen-image-2.1-turbo-Q4_K_M.gguf|diffusion_models/qwen-image-2.1-turbo-Q4_K_M.gguf|4199565120|8940e8b522af886e0c0f5afddf720e82dd223cb9a43580b5f61c4d740452ac20
image turbo|kimhagon/Qwen-Image-2.1-Turbo-Quantized|8372c9d6ba88a52f12c1293ff2943a1fcc0b465b|vae/qwen_image_2.1_vae_bf16.safetensors|vae/qwen_image_2.1_vae_bf16.safetensors|675509688|bb21f7473051e1ac368515dd3f2e15cd44d7a11748ee8823e1ddca3e4876b7c9
image turbo|Qwen/Qwen3-VL-8B-Instruct-GGUF|f982a07559d4a2f6c8744d840bf6fccab30eea96|Qwen3VL-8B-Instruct-Q4_K_M.gguf|text_encoders/Qwen3VL-8B-Instruct-Q4_K_M.gguf|5027784800|67d1659bfe71b89d50b45a4ad1a9e5b997e5bb16ce5da66a6a6167abd569e9e2
image turbo|Qwen/Qwen3-VL-8B-Instruct-GGUF|f982a07559d4a2f6c8744d840bf6fccab30eea96|mmproj-Qwen3VL-8B-Instruct-Q8_0.gguf|text_encoders/mmproj-Qwen3VL-8B-Instruct-Q8_0.gguf|752289728|c6ba85508d82f42590e6eb77d5340369ab6fecf107a7561d809523d8aa5f3bfd
'

usage() {
    cat <<'HELP'
Usage: ./download-models.sh [--list | --group NAME [--yes]]

Choose starter numbers separated by spaces or commas, or enter "a" for all.
--list shows download status under /home/user/aimodels.
--group selects a named group (for example qwen4, gyro, sqv2-20).
--yes skips the download confirmation when used with --group.
poly-qwen4 downloads both UD-Q4_K_XL shards and Qwen4's vision projector
for PolyStrata. MTP is embedded; no sidecar or trunk conversion is needed.
Then run ./install-polystrata.sh and ./run-polystrata.sh.
qwen4 downloads UD-Q4_K_M, a separate MTP sidecar and the shared projector
for the original Strata launcher (./install-strata.sh qwen4).
Inkling GGUFs use Mainline_Support. Existing copies of a different size
are saved with a .before-mainline suffix after the new download is verified.
Set MODEL_DIR to stage files elsewhere. The starters still use their configured paths.
Use the starter's installer to prepare any required runtime or tokenizer.
For Gyro-S, prepare the local pack with Strata's terminal/setup.py:
  --family gyro --model Gyro-S --gguf-dir /home/user/aimodels/llms
  --prepare-pack /home/user/aimodels/Strata-data/packs/gyro-gyro-s
HELP
}

mode=interactive
selection=
assume_yes=0
case "${1:-}" in
    '') [ "$#" -eq 0 ] || { usage >&2; exit 2; } ;;
    --help|-h) usage; exit 0 ;;
    --list) mode=list; [ "$#" -eq 1 ] || { usage >&2; exit 2; } ;;
    --group)
        selection=${2:-}
        if ! printf '%s\n' "$starters" | awk -F '|' -v group="$selection" '
            $1 == group { found=1 } END { exit !found }'; then
            printf 'Unknown group: %s\n' "$selection" >&2
            usage >&2
            exit 2
        fi
        mode=group
        case "$#:${3:-}" in
            2:) ;;
            3:--yes) assume_yes=1 ;;
            *) usage >&2; exit 2 ;;
        esac
        ;;
    *) usage >&2; exit 2 ;;
esac

present() {
    [ -f "$1" ] && [ -r "$1" ] && [ -s "$1" ] || return 1
    [ "$(stat -Lc %s -- "$1")" = "$3" ]
}

files_for() {
    printf '%s\n' "$manifest" | awk -F '|' -v groups="$*" '
        BEGIN {
            n = split(groups, selection, " ")
            for (i = 1; i <= n; i++) wanted[selection[i]] = 1
        }
        NF {
            n = split($1, groups_for_file, " ")
            for (i = 1; i <= n; i++) {
                if (("all" in wanted) || (groups_for_file[i] in wanted)) {
                    print
                    break
                }
            }
        }
    '
}

missing_files() {
    while IFS='|' read -r groups repo revision remote target size sha; do
        if [ -n "$target" ] && ! present "$model_dir/$target" "$remote" "$size"; then
            printf '%s|%s|%s|%s|%s|%s\n' "$repo" "$revision" "$remote" "$target" "$size" "$sha"
        fi
    done
}

download_file() (
    url="https://huggingface.co/$1/resolve/$2/$3"
    target="$model_dir/$4"
    size=$5
    sha=$6
    partial="$target.part"

    if present "$target" "$3" "$size"; then
        printf 'Already present: %s\n' "$target"
        return 0
    fi
    case "$3" in
        Mainline_Support/*) partial="$target.mainline.part" ;;
    esac
    mkdir -p -- "${target%/*}" || return 1
    printf 'Downloading %s\n' "$4"
    partial_size=0
    if [ -f "$partial" ]; then
        partial_size=$(stat -c %s -- "$partial") || return 1
    fi
    if [ "$partial_size" -gt "$size" ]; then
        rm -- "$partial" || return 1
        partial_size=0
    fi
    if [ "$partial_size" -lt "$size" ]; then
        curl --fail --location --progress-bar --retry 3 --connect-timeout 15 --continue-at - \
            --output "$partial" "$url" || return 1
    fi
    if ! printf '%s  %s\n' "$sha" "$partial" | sha256sum --check --status; then
        printf 'Checksum failed for %s. The partial download was removed.\n' "$target" >&2
        rm -- "$partial"
        return 1
    fi
    case "$3" in
        Mainline_Support/*)
            if [ -f "$target" ]; then
                backup="$target.before-mainline"
                if ! [ "$target" -ef "$backup" ]; then
                    ln -LT -- "$target" "$backup" || return 1
                fi
                printf 'Previous file saved at %s\n' "$backup"
            fi
            ;;
    esac
    mv -T -- "$partial" "$target"
)

printf 'Model directory: %s\n\n' "$model_dir"
count=0
missing_groups=0
while IFS='|' read -r group starter; do
    count=$((count + 1))
    missing=$(files_for "$group" | missing_files)
    if [ -n "$missing" ]; then
        status="$(printf '%s\n' "$missing" | wc -l) missing"
        missing_groups=$((missing_groups + 1))
    else
        status='downloaded'
    fi
    printf '  %2d) %-36s %s\n' "$count" "$starter" "$status"
done <<EOF_STARTERS
$starters
EOF_STARTERS

[ "$mode" != list ] || exit 0
if [ "$missing_groups" -eq 0 ]; then
    printf '\nAll model files are already downloaded.\n'
    exit 0
fi

while [ "$mode" = interactive ]; do
    printf '\nSelect starter numbers, a for all missing, or q to quit: '
    IFS= read -r choice || exit 0
    choice=$(printf '%s' "$choice" | tr ',' ' ')
    set -- $choice
    case "$*" in
        a|A) selection=all; break ;;
        q|Q) exit 0 ;;
    esac
    selection=
    for number do
        case "$number" in
            ''|*[!0-9]*) selection=; break ;;
        esac
        group=$(printf '%s\n' "$starters" | awk -F '|' -v number="$number" 'NR == number { print $1 }')
        if [ -z "$group" ]; then
            selection=
            break
        fi
        selection="$selection $group"
    done
    if [ -z "$selection" ]; then
        printf 'Enter one or more numbers from 1 to %s.\n' "$count" >&2
        continue
    fi
    pending=$(files_for $selection | missing_files)
    if [ -n "$pending" ]; then
        break
    fi
    printf 'The selected starters already have their model files.\n'
done

pending=$(files_for $selection | missing_files)
if [ -z "$pending" ]; then
    printf 'The selected starters already have their model files.\n'
    exit 0
fi
printf '\nFiles to download:\n'
printf '%s\n' "$pending" | awk -F '|' '
    { printf "  %s\n", $4; total += $5 }
    END { printf "\n%d file(s), %.2f GiB total.\n", NR, total / 1073741824 }
'
case "$pending" in
    *Mainline_Support/*) printf '\nExisting Inkling files of a different size will be backed up.\n' ;;
esac
if [ "$assume_yes" -ne 1 ]; then
    printf 'Download now? [y/N] '
    IFS= read -r answer || exit 0
    case "$answer" in
        y|Y|yes|Yes|YES) ;;
        *) exit 0 ;;
    esac
fi

for tool in curl flock sha256sum; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        printf 'Required command missing: %s\n' "$tool" >&2
        exit 1
    fi
done
mkdir -p -- "$model_dir"
# Serialize downloads to this directory so two instances cannot share a partial file.
exec 9<"$model_dir"
flock -x 9

failed=0
while IFS='|' read -r repo revision remote target size sha; do
    if ! download_file "$repo" "$revision" "$remote" "$target" "$size" "$sha"; then
        printf 'Download failed: %s\n' "$target" >&2
        failed=$((failed + 1))
    fi
done <<EOF_PENDING
$pending
EOF_PENDING
if [ "$failed" -gt 0 ]; then
    printf '\n%d download(s) failed. Run the script again to retry.\n' "$failed" >&2
    exit 1
fi
printf '\nSelected model files are ready in %s.\n' "$model_dir"
