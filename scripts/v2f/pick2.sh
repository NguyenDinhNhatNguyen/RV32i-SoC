#!/bin/bash
# pick2.sh - after the 6 V2-14 chains: rank layouts by period after route, queue IR + last GLS steps for the best 2
cd $HOME/v212_eval || exit 1
TAGS="p48 p52 opt46 opt48 opt50 opt52"; CNT=$HOME/queue_logs/.pick2_try
miss=""; for t in $TAGS; do [ -f pnr/out_soc_v214_$t/reports/slack_summary.txt ] || miss="$miss $t"; done
if [ -n "$miss" ]; then
  c=$(cat $CNT 2>/dev/null || echo 0)
  if [ "$c" -lt 12 ]; then echo $((c+1)) > $CNT; echo "chua xong:$miss, xep lai lan $((c+1))"; ~/bin/qsub_n36.sh pick2 "bash \$HOME/n36/pick2.sh"; exit 0; fi
  echo "het luot cho, chon trong cac ban da xong"
fi
rank=$(for t in $TAGS; do f=pnr/out_soc_v214_$t/reports/slack_summary.txt; [ -f $f ] || continue
  g=$t; [ $t = opt46 ] && g=opt_p46
  s=$(grep 'stage=postroute' $f | tail -1 | sed -n 's/.*setup_ns=\([-0-9.]*\).*/\1/p')
  p=$(sed -n 's/.*period=\([0-9.]*\).*/\1/p' syn/out_soc_$g/summary.txt | head -1)
  [ -n "$s" ] && [ -n "$p" ] && awk -v t=$t -v p=$p -v s=$s 'BEGIN{printf "%s %.3f\n", t, p-(s<0?s:0)}'
done | sort -k2 -n)
echo "xep hang (tag, chu ky thuc ns):"; echo "$rank"
echo "$rank" | head -2 | while read t per; do
  ~/bin/qsub_n36.sh fin_$t "bash \$HOME/n36/ir.sh $t $per; bash \$HOME/n36/v214.sh gls_min $t; bash \$HOME/n36/v214.sh gls_all $t"
done
