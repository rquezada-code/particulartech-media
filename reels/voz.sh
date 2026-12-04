#!/usr/bin/env bash
# Agrega voz en off al Reel 23:47. Uso: bash voz.sh [voz] [salida.mp4]
# Requiere en la carpeta: reel_23-47_sin_voz.mp4, music.wav, sfx.wav. Con el venv de edge-tts activo.
set -euo pipefail
VOICE="${1:-es-CL-CatalinaNeural}"
OUT="${2:-reel_23-47_con_voz.mp4}"
VIDEO="reel_23-47_sin_voz.mp4"
TEXTS=("Once cuarenta y siete de la noche. Llega un pedido." "Lo ves en la mañana… y ya le compró a otro." "Rebobinemos." "Ahora tu agente lo responde al tiro. Tú solo apruebas." "Conversemos.")
START=(0.4 6.4 9.05 10.4 14.6)
MAXD=(2.5 2.5 0.85 3.5 2.2)
for f in "$VIDEO" music.wav sfx.wav; do [ -f "$f" ] || { echo "Falta $f en esta carpeta"; exit 1; }; done
mkdir -p voz_tmp
INPUTS=(); FILT=""; LABELS=""
for i in 0 1 2 3 4; do
  n=$((i+1))
  if [ -z "${FAKE_TTS:-}" ]; then
    edge-tts --voice "$VOICE" --rate=+5% --text "${TEXTS[$i]}" --write-media "voz_tmp/v$n.mp3"
  fi
  raw="voz_tmp/v$n.mp3"; [ -f "$raw" ] || raw="voz_tmp/v$n.wav"
  src="voz_tmp/t$n.wav"
  ffmpeg -y -loglevel error -i "$raw" -af "silenceremove=start_periods=1:start_threshold=-45dB:stop_periods=1:stop_threshold=-45dB:stop_duration=0.15" -ar 44100 -ac 2 "$src"
  dur=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$src")
  tempo=$(python3 - "$dur" "${MAXD[$i]}" <<'PY'
import sys
d,m=float(sys.argv[1]),float(sys.argv[2])
t=max(1.0,d/m)
print(min(t,1.2))
PY
)
  fin=$(python3 -c "print(round(float('$dur')/float('$tempo'),2))")
  echo "Frase $n: dura ${dur}s, velocidad x${tempo}, termina en $(python3 -c "print(round(${START[$i]}+float('$fin'),2))")s (limite $(python3 -c "print(round(${START[$i]}+${MAXD[$i]},2))")s)"
  ffmpeg -y -loglevel error -i "$src" -filter:a "atempo=$tempo" -ar 44100 -ac 2 "voz_tmp/a$n.wav"
  INPUTS+=(-i "voz_tmp/a$n.wav")
  ms=$(python3 -c "print(int(${START[$i]}*1000))")
  FILT+="[$((i+3)):a]adelay=${ms}|${ms}[a$n];"
  LABELS+="[a$n]"
done
FILT+="${LABELS}amix=inputs=5:normalize=0:dropout_transition=0,volume=2dB,asplit=2[vm][vs];"
FILT+="[1:a]volume=-6dB[mq];[mq][vs]sidechaincompress=threshold=0.02:ratio=3:attack=10:release=250[md];"
FILT+="[md][vm][2:a]amix=inputs=3:normalize=0:duration=longest,loudnorm=I=-14:TP=-1.5:LRA=11[aout]"
ffmpeg -y -loglevel error -i "$VIDEO" -i music.wav -i sfx.wav "${INPUTS[@]}" -filter_complex "$FILT" -map 0:v -map "[aout]" -c:v copy -c:a aac -b:a 192k -t 17 "$OUT"
echo "Listo: $OUT"
ls -la "$OUT"
