#!/bin/sh
# Dung lượng ổ đĩa đã dùng. In ra một khối JSON; "every" là số giây giữa hai lần chạy.
df -k /System/Volumes/Data | awk 'NR == 2 {
  used = $3 / 1048576; free = $4 / 1048576; p = used / (used + free)
  printf "{\"title\":\"Ổ đĩa\",\"icon\":\"internaldrive\",\"value\":\"%d%%\",\"note\":\"Còn %d GB\",\"progress\":%.3f,\"every\":300,", p * 100, free, p
  printf "\"rows\":[{\"label\":\"Đã dùng\",\"value\":\"%d GB\"},{\"label\":\"Còn trống\",\"value\":\"%d GB\"}]}\n", used, free
}'
