#!/bin/sh
# OnePlus 9R: wait for the SM8250 card, then make the FE->BE routes available
# before Phosh/WirePlumber probes MultiMedia1/2 at boot.
i=0
while [ "$i" -lt 150 ]; do
	for c in /proc/asound/card[0-9]*; do
		[ "$(cat "$c/id" 2>/dev/null)" = "SM8250OnePlus9R" ] || continue
		idx=${c##*card}
		if amixer -c "$idx" cset name='TERT_MI2S_RX Audio Mixer MultiMedia1' 1 >/dev/null 2>&1; then
			amixer -c "$idx" cset name='MultiMedia2 Mixer TX_CODEC_DMA_TX_3' 1 >/dev/null 2>&1
			logger -t op9r-audio-early "applied early routes on card $idx after $i tries"
			exit 0
		fi
	done
	sleep 0.1
	i=$((i + 1))
done
logger -t op9r-audio-early "failed to find/route SM8250OnePlus9R"
exit 0
