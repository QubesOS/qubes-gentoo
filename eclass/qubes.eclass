# Maintainer: Frédéric Pierret <frederic.pierret@qubes-os.org>

# Workaround for verifying git tags
# Feature request: https://bugs.gentoo.org/733430
qubes_verify_sources_git() {
    local target_tag="$1"
    if [ -z "${target_tag}" ]; then
        die 'qubes_verify_sources_git: missing tag name!'
    fi

    local local_qubes_overlay_dir="${QUBES_OVERLAY_DIR:-/var/db/repos/qubes}"
    local tmp_gnupghome
    tmp_gnupghome="$(mktemp -d "${T:-/tmp}/qubes-gpg.XXXXXX")" || die 'mktemp failed'

    _qubes_cleanup_gnupghome() {
        GNUPGHOME="${tmp_gnupghome}" gpgconf --kill all >/dev/null 2>&1 || true
        rm -rf "${tmp_gnupghome}"
    }

    GNUPGHOME="${tmp_gnupghome}" gpg --batch --quiet --import \
        "${local_qubes_overlay_dir}/keys/qubes-developers-keys.asc" 2>/dev/null
    echo '427F11FD0FAA4B080123F01CDDFA1A3E36879494:6:' | \
        GNUPGHOME="${tmp_gnupghome}" gpg --batch --quiet --import-ownertrust 2>/dev/null

    if [ "${target_tag}" = "HEAD" ]; then
        local tag tag_header verify_output valid_found=0
        for tag in $(git tag --points-at=HEAD); do
            tag_header="$(git cat-file tag "refs/tags/${tag}" 2>/dev/null | sed -n 's/^tag //p;/^$/q')"
            [ "${tag_header}" = "${tag}" ] || continue
            verify_output="$(GNUPGHOME="${tmp_gnupghome}" git verify-tag --raw "refs/tags/${tag}" 2>&1)" || continue
            if printf '%s\n' "${verify_output}" | grep -q '^\[GNUPG:\] TRUST_\(FULLY\|ULTIMATE\)'; then
                valid_found=1
                break
            fi
        done
        _qubes_cleanup_gnupghome
        unset -f _qubes_cleanup_gnupghome
        if [ "${valid_found}" -eq 0 ]; then
            die 'Signature verification failed for HEAD!'
        fi
        return 0
    fi

    if ! git rev-parse -q --verify "refs/tags/${target_tag}" >/dev/null; then
        _qubes_cleanup_gnupghome
        unset -f _qubes_cleanup_gnupghome
        die "Tag ${target_tag} not found!"
    fi

    local tag_header
    tag_header="$(git cat-file tag "refs/tags/${target_tag}" 2>/dev/null | sed -n 's/^tag //p;/^$/q')"
    if [ "${tag_header}" != "${target_tag}" ]; then
        _qubes_cleanup_gnupghome
        unset -f _qubes_cleanup_gnupghome
        die "Tag header mismatch for ${target_tag} (got '${tag_header}')!"
    fi

    if [ "$(git rev-parse HEAD)" != "$(git rev-parse "refs/tags/${target_tag}^{commit}")" ]; then
        _qubes_cleanup_gnupghome
        unset -f _qubes_cleanup_gnupghome
        die "Checked-out HEAD does not match refs/tags/${target_tag}!"
    fi

    local verify_output verify_rc=0
    verify_output="$(GNUPGHOME="${tmp_gnupghome}" git verify-tag --raw "refs/tags/${target_tag}" 2>&1)" || verify_rc=$?
    _qubes_cleanup_gnupghome
    unset -f _qubes_cleanup_gnupghome

    if [ "${verify_rc}" -ne 0 ] || \
       ! printf '%s\n' "${verify_output}" | grep -q '^\[GNUPG:\] TRUST_\(FULLY\|ULTIMATE\)'; then
        die "Signature verification failed for tag ${target_tag}!"
    fi
}
