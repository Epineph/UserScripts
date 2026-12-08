---
title: "Norman Borlaug"
subtitle: "Buğday ıslahı ve açlıkla mücadele"
author: "Heini Winther Johnsen"
date: "8 Aralık 2026"
lang: tr
documentclass: scrartcl
papersize: a4
geometry: [hmargin=2.4cm, vmargin=2.2cm]
fontsize: 11pt
linestretch: 1.16
mainfont: DejaVu Serif
sansfont: DejaVu Sans
monofont: DejaVu Sans Mono
colorlinks: true
linkcolor: TarlaYesili
urlcolor: TarlaYesili
header-includes:
  - |
    ```{=latex}
    \usepackage{tcolorbox}
    \definecolor{TarlaYesili}{HTML}{205442}
    \definecolor{Basak}{HTML}{896022}
    \addtokomafont{disposition}{\color{TarlaYesili}}
    \RedeclareSectionCommand[beforeskip=1.1em,afterskip=.4em]{subsection}
    \makeatletter
    \renewcommand{\maketitle}{%
      {\usekomafont{title}\Huge\@title\par}
      {\usekomafont{subtitle}\large\@subtitle\par}
      \smallskip
      {\sffamily\small\@author\enspace·\enspace\@date\par}
      \medskip}
    \makeatother
    \tcbset{sharp corners, boxrule=0pt, leftrule=2pt,
      left=9pt, right=9pt, top=5pt, bottom=5pt}
    \renewtcolorbox{quote}{colframe=TarlaYesili, colback=TarlaYesili!6,
      coltext=TarlaYesili, fontupper=\large,
      before upper={\setlength{\parskip}{.4em}}}
    \tcolorboxenvironment{verbatim}{colframe=Basak, colback=Basak!8}
    ```
  - |
    ```{=html}
    <style>
    body { max-width: 44rem; margin-inline: auto; line-height: 1.55; }
    h1, h2, a { color: #205442; }
    blockquote, pre { margin: 1rem 0; padding: .6rem 1rem; }
    blockquote { color: #205442; background: #f2f6f4;
      border-left: .2rem solid #205442; }
    blockquote p { margin: .35rem 0; }
    blockquote strong { font: bold 1.25em/1.3 sans-serif; }
    pre { color: #302719; background: #f7f3eb;
      border-left: .2rem solid #896022; overflow-x: auto; }
    </style>
    ```
---

> **Bir milyara kadar insanın hayatı kurtulmuş olabilir.**
>
> Bu sayı, Borlaug’un öncülük ettiği çalışmalar için [Dünya Gıda Ödülü
> Vakfının verdiği tahmindir][vakif]. Yeni buğday çeşitleri hiç ekilmeseydi
> kaç kişinin açlıktan öleceğini kesin olarak bilemiyoruz.

ABD’nin Iowa eyaletinde bir çiftçi ailesinde büyüyen Norman Borlaug
(1914–2009), Minnesota Üniversitesinde önce ormancılık, sonra bitki
hastalıkları okudu. 1944’te Meksika’da buğday tarlalarını vuran kara pas
hastalığıyla mücadele eden bir araştırma ekibine katıldı.[^yasam]

Meslektaşı Ronald L. Phillips, Borlaug’un araştırmalarını anlatmayı sevdiğini
hatırlıyordu. Birlikte yaptıkları sohbetlerde onun kendi ödüllerinden söz
ettiğini hiç duymamıştı.[^phillips]

## Ağır başağı taşıyan buğday

Borlaug ve ekibinin geliştirdiği ilk dayanıklı çeşitler uzun saplıydı.
Başaklar ağırlaştığında saplar bükülüyor, yere yatan buğdayı biçmek
güçleşiyordu. Ekip **geleneksel bitki ıslahıyla** bu çeşitleri kısa saplı
buğdaylarla çaprazladı. Yeni çeşitler hem kara pasa dayanıyor hem de ağır
başakları taşıyabiliyordu. Sulama ve gübrelemeyle çiftçiler aynı tarladan
daha fazla buğday hasat edebildi.[^bugday]

Meksika’nın iki bölgesinde ekim mevsimleri farklıydı. Ekip bir bölgede
hasat ettiği buğdayın tohumunu aynı yıl öteki bölgede ekti.[^iki-bolge]

```
Kış   Yaqui Vadisi     İlk kuşak, sulanan ovada
Yaz   Toluca yaylası   İkinci kuşak, serin yaylada
```

Böylece yılda **iki kuşak** yetiştirebildiler. Her iki yerde de iyi ürün
veren bitkileri seçerek farklı iklimlere uyum sağlayan çeşitler geliştirdiler.

## Çukurova’da çiftçilerin seçimi

1965’te Tarsus’ta bir çiftlikte iki kısa saplı buğday çeşidi denendi.
Hasadı gören Çukurovalı yaklaşık yüz çiftçi birikimlerini bir araya getirdi.
Devletin desteğiyle Meksika’dan 60 ton _Sonora 64_ tohumu aldılar ve
1966 sonbaharında Adana çevresinde ektiler.[^turkiye]

`\newpage`{=latex}

## Hindistan’da hasat nasıl değişti?

1960’larda Hindistan ve Pakistan’daki araştırmacılar Meksika kökenli
buğdayları yerel koşullara uyarladı. Çiftçilerin bu çeşitleri ekmesiyle
**Yeşil Devrim** Güney Asya’da da yayıldı.

![][hasat]{width=96%
alt="Hindistan’da yıllık buğday üretimi 1964–65’te 12,26 milyon tondu.
Ertesi yıl 10,40 milyona düştü, 1969–70’te 20,09 milyona ulaştı."}

Beş yılda Hindistan’ın yıllık buğday üretimi **7,83 milyon ton** arttı.
Ekim alanı genişlerken hektar başına verim de 913 kilogramdan 1.208
kilograma çıktı.[^hindistan]

$$
\text{Üretimdeki artış oranı}
  = \frac{20{,}09 - 12{,}26}{12{,}26}
  \approx 0{,}639 = \%63{,}9
$$

Tahıl ucuzlayınca yoksul aileler daha fazla gıda alabildi. Sulama olanağı
sınırlı yerlerde çiftçiler verim artışından daha az yararlandı. Bazı
bölgelerde aşırı sulama ve gübre kullanımı su kaynaklarına zarar verdi,
yerel buğday çeşitlerinin ekim alanı daraldı.[^cevre]

## Nobel’i kiminle paylaşmak istedi?

“Yeşil Devrim’in babası” diye anılan Borlaug, **1970 Nobel Barış Ödülü’nü**
açlığı azaltarak barışa yaptığı katkı için aldı. Oslo’da kendisini açlığa
karşı çalışan ekibin bir üyesi olarak tanıttı. Ödülün yüklediği sorumluluğu
getirdiği onurdan daha büyük gördüğünü ve her ikisini de çalışma
arkadaşlarıyla paylaşmak istediğini söyledi.[^nobel]

Birleşmiş Milletler Gıda ve Tarım Örgütüne yazdığı mektupta araştırmacıların,
eğitimcilerin, kamu görevlilerinin ve **milyonlarca çiftçinin** emeğini andı.

> “Nobel Komitesi 1970 Nobel Barış Ödülü’nü bana verdiğinde aslında ödülü
> tarıma vermiş oldu.”
>
> — [Norman Borlaug, 3 Kasım 1970][mektup] (İngilizceden çeviri)

[^phillips]:
    Ronald L. Phillips, ABD Ulusal Bilimler Akademisi,
    [_Norman E. Borlaug_][phillips] (2013, s. 8).

[^yasam]: Amerikan Fitopatoloji Derneği, [_Norman Borlaug_][yasam].

[^bugday]:
    ABD Tarım Bakanlığı, [_High-Yielding Varieties of Wheat in
    Developing Countries_][bugday] (1971).

[^iki-bolge]:
    Uluslararası Mısır ve Buğday Geliştirme Merkezi (CIMMYT),
    [Toluca’daki ıslah çalışmaları][toluca].

[^hindistan]:
    Hindistan Tarım Bakanlığı, [_Agricultural Statistics at a
    Glance 2023_, tablo 2.5(a)][hindistan].

[^turkiye]:
    ABD Tarım Bakanlığı, [Türkiye’deki ilk ekimlerin kaydı][turkiye]
    (1971, s. 20).

[^cevre]:
    Prabhu Pingali, [Yeşil Devrim’in etkileri ve sınırları][cevre]
    (_PNAS_, 2012). Yerel çeşitler için bkz. [Pencap’ta buğday tarımı][pencap].

[^nobel]:
    [Norveç Nobel Komitesinin ödül gerekçesi][nobel] ve Borlaug’un
    [10 Aralık 1970 tarihli kabul konuşması][konusma].

[vakif]: https://www.worldfoodprize.org/about/norman-borlaug/
[phillips]: https://www.nasonline.org/wp-content/uploads/2024/06/borlaug-norman.pdf#page=8
[yasam]: https://www.apsnet.org/edcenter/apsnetfeatures/Pages/NormanBorlaug.aspx
[bugday]: https://esmis.nal.usda.gov/sites/default/release-files/jq085j963/pr76f651q/3197xq56x/ERSF-09-11-1971_High_Yield_Varieties_of_Wheat_in_Developing_Countries.pdf
[toluca]: https://www.cimmyt.org/news/historic-wheat-research-station-poised-to-host-cutting-edge-research/
[hindistan]: https://nccd.gov.in/uploads/Agricultural_Statistics_at_a_Glance_2023_64c3ac54bf.pdf#page=83
[hasat]: borlaug-bugday-uretimi.svg
[turkiye]: https://esmis.nal.usda.gov/sites/default/release-files/jq085j963/pr76f651q/3197xq56x/ERSF-09-11-1971_High_Yield_Varieties_of_Wheat_in_Developing_Countries.pdf#page=26
[cevre]: https://doi.org/10.1073/pnas.0912953109
[pencap]: https://doi.org/10.1111/j.1467-8489.2008.00435.x
[nobel]: https://www.nobelpeaceprize.org/laureates/1970
[konusma]: https://www.nobelprize.org/prizes/peace/1970/borlaug/acceptance-speech/
[mektup]: https://www.fao.org/4/x5591E/x5591e0b.htm

<!-- PDF oluşturmak için Markdown ve SVG dosyalarını aynı dizinde tutun.
O dizinde aşağıdaki komutu çalıştırın.
pandoc 'Pandoc için hazır hali aşağıda.md' --pdf-engine=xelatex -o borlaug.pdf
-->
