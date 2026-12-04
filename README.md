# atomcam_tools

このツールキットは、ATOMCam/ATOMCam2/AtomSwing/WyzeCamV3の機能を拡張するツール及びスクリプトをまとめたものです。

[mnakada さんの atomcam_tools](https://github.com/mnakada/atomcam_tools) を fork しています。
現在の開発者である mnakada さんと オリジナルの作者 bakueikozo さんに深く感謝申し上げます。

利用にあたって、カメラメーカへの問い合わせなどは厳に慎むべきです。
それ以外は自由に利用できますが、悪用または他人へ迷惑をかけた場合の責任は、コードを利用した者が負うべきものとします。

セキュリティに関しては、オリジナルと同様の注意事項がありますので fork 元の注意事項を必ず参照してください。

## 追加・修正している機能
- [Fix] hostname取得後のパイプがcloseされずゾンビプロセスとして残る問題を修正.
- [Fix] timelapse_hook_geocentric.sh でカメラ移動のリトライと待ち時間が機能していない問題を修正.
- [Fix] SDカード上の atom_root.squashfs がサイズでしか比較されず、純正ファームの rootfs が更新されても作り直されない問題の修正.
- [Fix] 日付をまたぐ録画スケジュール（例: 17:30〜06:30）で常時録画・検知録画が保存されない問題を修正.
- [Fix] RTSP で確保されるバッファメモリを圧縮に見合ったサイズに削減.
- [Fix] Web 画面で設定を保存すると、hack.ini の CONFIG_VER が 1.0.1 に戻る問題の修正.
- [Feature] 時刻合わせを確実に行うため、ネットワークの起動を待ち、ntpd が自動で再起動する機能の追加.
- [Feature] 機能を拡張した際の動作確認を容易にするため、実機用テストの機能を追加.

- [Refine] go2rtcのメモリ利用量削減.
- [Refine] Sambaのメモリ利用量削減.
- [Refine] cronのログ改善
- [Feature] Main HD のタイムスタンプの大きさを選べる機能の追加.
- [Feature] 静止画（JPEG）の画質を高画質に設定できる機能の追加.

（以上は本家にマージされました。ありがとうございます!）

- [Fix] (Swing)再起動やモーターの反転の際に位置がずれる問題の修正.
- [Fix] Web画面でSDカードへの保存設定を書き込んだ時の問題の修正.
- [Fix] 直接記録した常時録画を移すときの一時ファイルの問題の修正.
- [Feature] JPEGストリームをMJPEGのmp4で保存する設定の追加.
- [Feature] ゲインと露出を読むコマンドの追加.
- [Feature] 夜の星空撮影向けに、露出が最大となる100ms（10fpsの1フレーム相当）にする設定の追加.
- [Feature] Web UIにカスタムバージョンを表示.
- [Feature] 時刻を指定して、撮影条件と方向を変える機能(Preset Schedule)の追加.
- [Feature] AEの15x15区画の明るさと重みを読み書きするコマンド（video aezone / aeweight / aefreeze）の追加.
- [Feature] 晴れた夜空の部分だけでAEを測り、空の明るさに合わせてコントラストを調整する機能（skyae）の追加.
- [Feature] 再起動で消えないログ（負荷・メモリー・通信・syslog・ntpd）をSDカードの sdlog フォルダに残す機能の追加.
- [Refine] 動画のビットレートの上限を3000kbpsから6000kbpsに引き上げ.

オリジナルにバグが見つかった場合は、随時PRを送っていきます。

## 星空の撮影に向けた機能

このforkは、ATOMCamを星空・流星の撮影に使うための機能を充実させています。
主としてATOMSwingを対象にして、昼は特定の方向に向けてカラーでタイムラプスを撮影、夜になったら空に向けて露出を最大にしてコントラストを調整し、流星撮影を行うことを目的にしています。

| 機能 | 内容 |
|---|---|
| 露出の上限 | 夜の露出をフレームの長さいっぱい（10fpsで100ms、15fpsで約67ms）まで延ばす（`video expr`） |
| 15fps・6000kbps | 流星を滑らかに、星の細部を削らずに録画する（下の「夜空向けの動画設定」） |
| skyae | 雲や街明かりに引きずられずに、晴れた空でAEを測り、cont（コントラスト）を空の明るさに合わせる（下の「夜空のAE（skyae）」） |
| Preset Schedule | 時刻を指定して、向き・昼夜モード・露出・ゲイン・cont・skyaeなどをまとめて切り替える |
| MJPEG録画 | JPEGストリームをMJPEGのmp4で保存する（容量、通信と記録の帯域を消費します） |
| ゲインと露出の読み出し | `video gain` で今のゲインと露出を読む。調整や記録に使う |
| SDカードのログ | 予定外の再起動の原因を後から調べられるように、ログを `/media/mmc/sdlog` に残す |

## 機能拡張されたwebインターフェース
カメラ画像：　タイムスタンプを小さくでき、星空の撮影で感度をMAX （3500ライン, 10fpsのとき）まで上げることができます。
<img width="1721" height="1108" alt="カメラ画像" src="https://github.com/user-attachments/assets/95fb947f-5909-4df5-8566-908b2b70a2fa" />

カメラ設定：　露出をMaxにできます。
<img width="1716" height="1108" alt="カメラ設定" src="https://github.com/user-attachments/assets/4dc3da5d-acb1-4e58-bdc7-263c89d445e0" />

スケジュール機能：　時間とコマンドを指定して、動作をスケジューリングできます。タイムラプスや録画、再起動のスケジュールも一括して表示させることができ、設定変更時に干渉があると警告を表示します。
<img width="1718" height="1108" alt="スケジュール" src="https://github.com/user-attachments/assets/870eb26e-05e2-4f22-9591-821a74103dee" />

システム設定画面を拡張して、タイムスタンプの大きさと jpeg 画像のクオリティを変更できるようにしました。
<img width="1712" height="1108" alt="システム設定" src="https://github.com/user-attachments/assets/a060be19-6f94-4d0a-b86f-58706dcd1a49" />

### 夜空に適した自動露出調整(AE)機能（skyae）

#### 夜空を撮影するときに何が問題となるか？

- **雲や街明かり**: 標準のAEは画面全体（中央重点）の明るさで露出とゲインを決めます。明るい雲や街明かりが画面に入ると、ゲインが下がり、晴れている部分の星まで暗くなります。
- **ゲインの往復（ちらつき）**: アナログゲイン（again）は段でしか変わりません（例: 191, 202, 205, 215）。202と205の間はAEが1.07倍と見込んでいるのに、センサーでは約1.2倍変わります。曇りの夜など、欲しいゲインがこの間に入ると、AEが2つの段を1秒ほどの周期で往復し、画面の明るさが20%ほど揺れます。
- **空の明るさとコントラスト**: 星がいちばんよく見えるcontは、空の明るさで変わります。街明かりで空が明るい宵と、空が暗くなった深夜では最適な値が違いますが、Preset Scheduleでは時刻でしか変えられません。

#### skyaeの仕組み

`/scripts/sky_ae.sh` が数秒ごとに次のことを繰り返します。

1. **空の区画を選ぶ**: AEの15x15区画（1区画は128x72画素）の明るさを読み（`video aezone`）、外周の2列を除いた内側の11x11=121区画のうち、暗い方から20%目の区画の明るさ（p20）を基準に、`p20 × 1.25 + 4` 以下の区画を「空」とします。広角レンズの四隅はノイズが残りやすく、月明りや街明かりも入りやすいので、外周は測りません。
2. **空だけで測る**: 空の区画の重みを8、ほかを0にしてAEに渡します（`video aeweight`）。暗い夜空ではゲインが上限（`video again` / `video dgain` で決めた値）に張り付き、薄明や月明かりではAEが空を目標の明るさに保ちます。
3. **往復を止める**: ゲインを短い間隔で読み、againが2つの段の間を往復していたら、againの上限を上の段の1つ下に下げて、細かい段をdgainで埋めさせます。dgainが十分上がったら（AEがもっとゲインを求めたら）上限を戻します。往復した段の組は `/media/mmc/sdlog/sky_ae.pairs` に覚えておき、次からは往復が始まる前に上限を下げます。
4. **contを空の明るさに合わせる**: p20（contをかける前の空の明るさ）を約1分でならし、表（`SKY_CONT_TABLE`）からcontを決めます。表の点の間は直線で補い、範囲の外は端の値を使います。contは1周期に1ずつ動かし、目標から2以上離れたときに動き始めます。

cont の表は、星がいちばんよく見える値（空の床が黒に沈む少し手前）を実測し、目で見て決めたものです（15fps、露出2350ライン、H.264 6000kbps）。

| p20（空の明るさ） | 8   | 12  | 16  | 20  | 22  | 25  | 28〜 |
| ----------------- | --- | --- | --- | --- | --- | --- | ---- |
| cont              | 166 | 174 | 182 | 190 | 195 | 199 | 200  |

暗い空でcontが高すぎると、空の床がH.264の黒（輝度14）に張り付き、暗い星が床と一緒に消えます。明るい空ではcontを上げて、空を黒くしてノイズを抑えます。

#### 使い方

推奨条件：15fps、露出2350ライン(15fpsの66msに対応した値)、H.264（Main）、ビットレート 6000kbps。

10fpsにすると露出時間が1フレーム100msになりますが、スムーズさが失われるのと速い事象（流星など）の識別が難しくなります。

Preset Scheduleのコマンド `skyae on|off` で開始・停止します。夜の設定の最後に `skyae on`、昼の設定に `skyae off` を入れます。

**プリセット機能で、夜の撮影条件をまとめて登録し、時刻を指定して起動させるのが便利です。**

- コマンドの別名を定義
  - night_mode15

    property nightVision on | video expr auto 0 1 2350 | video fps 15 | video bitrate 0 6000 | video expr auto 0 2350 2350 | video aecomp 110 | video again 217 | video dgain 24 | video cont 186 | video bri 134 | video expr auto 0 2350 2350 | skyae on

  - day_mode

    video fps 30 | video bitrate 0 960 | skyae off | video expr auto 0 1 3500 | video aecomp 128 | video dgain 64 | property nightVision auto | video cont 128 | video bri 128

| プリセットの時刻 | コマンド |
| ----- | ----- |
| 17:35 | (メンテナンスの項目で設定) reboot |
| 17:40 | night_mode15 \| move 214 144 |
| 18:00 | (録画設定-録画スケジュールで) 録画開始 |
| 05:39 | (録画設定-録画スケジュールで) 録画終了 |
| 05:39 | move 306 105 \| day_mode |

例えば内部の設定値としては下記のように保持しています。

```
PRESET_ALIAS=night_mode15 property nightVision on | video expr auto 0 1 2350 | video fps 15 | video bitrate 0 6000 | video expr auto 0 2350 2350 | video aecomp 110 | video again 217 | video dgain 24 | video cont 186 | video bri 134 | video expr auto 0 2350 2350 | skyae on;day_mode video fps 30 | video bitrate 0 960 | skyae off | video expr auto 0 1 3500 | video aecomp 128 | video dgain 64 | property nightVision auto | video cont 128 | video bri 128;
PRESET_SCHEDULE=05:39 move 306 105 | day_mode;17:40 move 214 144 | night_mode15;
```

- `video again` / `video dgain` はゲインの**上限**です。skyaeはこの上限の中でAEを動かします。
- `video cont` はskyaeが開始したときの初期値です。skyaeはそこから表の値へ1ずつ動かし、停止すると開始前の値に戻します。
- 手で（または別のプリセットで）`video cont` を変えると、cont の調整はその時点で止まり、次の開始まで手で入れた値のままになります。ゲインの往復を防ぐagainの上限も同じで、ほかから変えられるとそれに従います。

sshから直接操作することもできます。

```sh
/scripts/sky_ae.sh start    # 開始（動いているときは何もしない）
/scripts/sky_ae.sh stop     # 停止。AEの重み、againの上限、contを開始前に戻す
/scripts/sky_ae.sh status   # 今の状態
```

#### 設定

設定は開始のときに `/etc/sky_ae.conf`（ファームウェアの既定値）、続いて `/media/mmc/sky_ae.conf`（SDカード）の順に読みます。SDカードのファイルに書いた変数だけが既定値を上書きし、ファームウェアを更新しても残ります。変えたら `stop` と `start` で読み直させます。

```sh
cp /etc/sky_ae.conf /media/mmc/sky_ae.conf   # 既定値を写して編集する
vi /media/mmc/sky_ae.conf
/scripts/sky_ae.sh stop; /scripts/sky_ae.sh start
```

| 変数                                   | 既定値        | 意味                                                   |
| -------------------------------------- | ------------- | ------------------------------------------------------ |
| `SKY_CONT`                             | on            | offでcontを変えない                                    |
| `SKY_CONT_TABLE`                       | 上の表        | `"p20:cont ..."`。空にするとcontを変えない             |
| `SKY_CONT_MIN` / `SKY_CONT_MAX`        | 166 / 200     | contの範囲                                             |
| `SKY_INTERVAL`                         | 5             | 周期の間の待ち（秒）                                   |
| `SKY_PCT` / `SKY_RATIO` / `SKY_MARGIN` | 20 / 1.25 / 4 | 空の区画: p`SKY_PCT` × `SKY_RATIO` + `SKY_MARGIN` 以下 |
| `SKY_BORDER`                           | 2             | 測らない外周の列数                                     |
| `SKY_HUNT_SAMPLES` / `SKY_HUNT_FLIPS`  | 10 / 3        | 1周期にゲインを読む回数と、往復とみなす回数            |
| `SKY_HUNT_RELEASE`                     | 16            | againの上限を戻すdgain                                 |

#### ログ

`/media/mmc/sdlog/sky_ae.log` に1分ごとと、開始・停止・上限の変更のときに書きます。

```
2026/12/03 22:52:46 sky_p20,threshold,zones,max=11,17,121,12 gain=45363,215,23,66299,12 again_cap=217 cont=174/174 aecomp=110
```

p20、空とみなす閾値、空の区画の数（内側の121区画のうち）、内側でいちばん明るい区画、ゲイン（合計×256、again、dgain、露出µs、AEの輝度）、againの上限、cont（今の値/目標）です。

調整のために、`/media/mmc/sdlog/sky_ae.zonelog` というファイルを置くと、周期ごとに全区画の明るさを `/media/mmc/sdlog/sky_ae_zones_<日付>.log` に書きます（1時間に約0.5MB）。

### 夜空向けの動画設定（15fps・6000kbps）

`video bitrate` の上限を3000kbpsから6000kbpsに上げ、Web画面のMainのビットレートも6000まで選べるようにしました。15fpsの夜空では、3000kbpsでもフレームごとの星の細部が削られていました。エンコーダーは約6075kbpsで頭打ちになるので、上限を6000としています（1080pでは指定値の3/4を目標、指定値を最大として符号化します）。

```
video fps 15 | video bitrate 0 6000
```

15fpsでは1フレームが約67msなので、露出の上限は2350ライン（`video expr auto 0 2350 2350`）にしています。


## 動作確認バージョン

 このforkは以下のATOMCamのVersionで動作確認しています。更新した場合機能が使えなくなることもあるのでご注意ください。

 ATOMSwing 4.37.1.182

## ファームウェアの更新について

以下は自分でビルド、またはこのリポジトリから取得したatomcam_tools.zipに、SD-Cardを抜かずに入れ替える手順です。防水性能を保持するため、SDカードはなるべく抜き差ししないことが大事です。

このリポジトリのatomcam_tools.zip は、オリジナルの mnakada版のソースコードの上に機能を追加しています。従って事前にmnakada版を置く必要はなく、また上書きしても問題ありません。

**Web画面のatomcam_toolsのupdate機能は本家GitHubのLatestイメージをダウンロードして入れ替えます。自分でビルドしたイメージを使っている場合は、その変更が失われるので使わないでください。**

### 1. ビルド(このリポジトリにあるatomcam_tools.zipを使う場合は不要です)

```sh
make build-local   # ビルド用のコンテナが起動済みのとき（未起動ならmake）
```

`atomcam_tools.zip`が生成されます。origin/mainに含まれないコミットからビルドすると、Versionは`2.6.2.custom_<コミット>`のようになります。

### 2. 現在のファームウェアのバックアップ

戻せるように、SD-Card上の現在のファイルをPCに保存しておきます。

```sh
mkdir -p backup/<現在のVersion>
for f in factory_t31_ZMC6tiIDQN rootfs_hack.squashfs; do
  ssh root@atomcam.local "cat /media/mmc/$f" > backup/<現在のVersion>/$f
done
```

現在のVersionはWeb画面か`cat /etc/atomhack.ver`で確認できます。

### 3. 更新ファイルを置く

`atomcam_tools.zip`をSD-Cardの`update`フォルダ（カメラからは`/media/mmc/update/`）に置きます。

```sh
ssh root@atomcam.local 'cat > /media/mmc/update/atomcam_tools.zip && sync' < atomcam_tools.zip
```

### 4. 再起動

Web画面のメンテナンスの再起動か、次のコマンドで再起動します。録画を止めてsyncしてから再起動されます。

```sh
curl -s -X POST -H 'Content-Type: application/json' -d '{"exec":"reboot"}' http://atomcam.local/cgi-bin/cmd.cgi
```

起動時にinitramfsが更新ファイルを処理します。

- zipからは`factory_t31_ZMC6tiIDQN`と`rootfs_hack.squashfs`だけが展開されます。`authorized_keys`と`hostname`は変更されません。
- それぞれファイルサイズがヘッダーの値と一致したときだけ入れ替えます。一致しないファイルは`update`フォルダに残ります。
- rootfsを入れ替えるとswapファイルが作り直されます。kernel（factory_t31_ZMC6tiIDQN）を入れ替えたときはもう一度再起動します。

ATOMSwingでは、再起動を指示してから1分半程度でsshにつながりました。

### 5. 確認

```sh
ssh root@atomcam.local cat /etc/atomhack.ver   # 新しいVersionになっていること
make test-device                               # tests/device/smoke.sh
```

`make test-device`で`ARGS=-d`を付けると、停止を伴うテストも実行します。

### 戻す場合

バックアップした`factory_t31_ZMC6tiIDQN`と`rootfs_hack.squashfs`を`/media/mmc/update/`に置いて再起動します。zipにまとめなくても、ファイルごとに同じ手順で入れ替わります。

### Copyright

ライセンスは、私が独自に拡張したものを含めて全て原著者の取り扱いに準じます。

詳しくはLICENSEファイルを参照してください.
