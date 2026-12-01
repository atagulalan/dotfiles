# shellcheck shell=bash
# Ortak yardimcilar: bootstrap.sh ve alt scriptler `source`lar.
#
# Ortam degiskenleri (bootstrap.sh ayarlar; elle calistirirken bos kalabilir):
#   DOTFILES_YES=1     onay sorularina beklemeden "evet" (farklar yine yazdirilir)
#   DOTFILES_SKIP      atlanan bilesenler, bosluklu: "ollama virt immich"
#   DOTFILES_INFO      sona birakilan bilgi notlarinin yazildigi dosya
#   DOTFILES_POST      kurulum sonrasi elle yapilacaklarin yazildigi dosya

# ask "Soru?"  -> 0 = evet. Enter = evet; DOTFILES_YES=1 ise sormaz.
ask() {
    if [[ ${DOTFILES_YES:-0} == 1 ]]; then
        echo "$1 [E/h] e (otomatik)"
        return 0
    fi
    local a
    read -rp "$1 [E/h] " a
    [[ ! $a =~ ^[hHnN] ]]
}

# skipped <bilesen>  -> 0 = kullanici bu bileseni secmedi
skipped() { [[ " ${DOTFILES_SKIP:-} " == *" $1 "* ]]; }

# note "metin": hemen yazdirir ve sondaki ozete ekler
note() {
    echo "BILGI: $*"
    [[ -n ${DOTFILES_INFO:-} ]] && printf '%s\n' "$*" >>"$DOTFILES_INFO"
    return 0
}

# post "metin": kurulum sonrasi elle yapilacaklar listesine ekler
post() {
    echo "SONRA: $*"
    [[ -n ${DOTFILES_POST:-} ]] && printf '%s\n' "$*" >>"$DOTFILES_POST"
    return 0
}

# retry <deneme> <komut...>: ag islemleri icin, artan beklemeyle tekrar dener
retry() {
    local n=$1 i=1
    shift
    until "$@"; do
        ((i >= n)) && { echo "Basarisiz ($n deneme): $*" >&2; return 1; }
        echo "Tekrar deneniyor ($((i + 1))/$n, $((i * 5)) sn sonra): $*" >&2
        sleep $((i * 5))
        i=$((i + 1))
    done
}
