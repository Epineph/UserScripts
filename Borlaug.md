---
title: "Norman Borlaug"
subtitle: "Wheat breeding and the fight against hunger"
author: "Heini Winther Johnsen"
date: "December 8, 2026"
lang: en
documentclass: scrartcl
papersize: a4
geometry: [hmargin=2.4cm, vmargin=2.2cm]
fontsize: 11pt
linestretch: 1.16
mainfont: DejaVu Serif
sansfont: DejaVu Sans
monofont: DejaVu Sans Mono
colorlinks: true
linkcolor: FieldGreen
urlcolor: FieldGreen
header-includes:
  - |
    ```{=latex}
    \usepackage{tcolorbox}
    \definecolor{FieldGreen}{HTML}{205442}
    \definecolor{WheatGold}{HTML}{896022}
    \addtokomafont{disposition}{\color{FieldGreen}}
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
    \renewtcolorbox{quote}{colframe=FieldGreen, colback=FieldGreen!6,
      coltext=FieldGreen, fontupper=\large,
      before upper={\setlength{\parskip}{.4em}}}
    \tcolorboxenvironment{verbatim}{colframe=WheatGold, colback=WheatGold!8}
    ```
  - |
    ```{=html}
    &lt;style&gt;
    body { max-width: 44rem; margin-inline: auto; line-height: 1.55; }
    h1, h2, a { color: #205442; }
    blockquote, pre { margin: 1rem 0; padding: .6rem 1rem; }
    blockquote { color: #205442; background: #f2f6f4;
      border-left: .2rem solid #205442; }
    blockquote p { margin: .35rem 0; }
    blockquote strong { font: bold 1.25em/1.3 sans-serif; }
    pre { color: #302719; background: #f7f3eb;
      border-left: .2rem solid #896022; overflow-x: auto; }
    &lt;/style&gt;
    ```
---

&gt; **As many as one billion lives may have been saved.**
&gt;
&gt; This is the estimate given by the [World Food Prize Foundation][foundation]
&gt; for the work led by Borlaug. We cannot know with certainty how many people
&gt; would have died from hunger if the new wheat varieties had never been planted.

Growing up on a family farm in Iowa, USA, Norman Borlaug (1914–2009) studied
forestry and later plant pathology at the University of Minnesota. In 1944,
he joined a research team in Mexico that was working to combat stem rust,
a disease devastating wheat fields.[^life]

His colleague Ronald L. Phillips recalled that Borlaug enjoyed talking about
his research. In all their conversations, Phillips never heard him talk about
his own awards.[^phillips]

## Wheat That Could Carry Heavy Grain Heads

The first resistant varieties developed by Borlaug and his team had long
stalks. As the grain heads became heavier, the stalks bent over, making the
lodged wheat difficult to harvest. The team used **traditional plant breeding**
to cross these varieties with short-stemmed wheat. The new varieties were both
resistant to stem rust and capable of supporting heavy grain heads. With
irrigation and fertilizer, farmers were able to harvest more wheat from the
same fields.[^wheat]

The growing seasons differed between two regions of Mexico. The team planted
seed harvested in one region during the same year in the other region.[^two-regions]

```
Winter   Yaqui Valley      First generation in the irrigated lowlands
Summer   Toluca Highlands  Second generation in the cool highlands
```

This allowed them to grow **two generations per year**. By selecting plants
that performed well in both locations, they developed varieties adapted to
different climates.

## Farmers’ Choice in Çukurova

In 1965, two short-stemmed wheat varieties were tested on a farm in Tarsus,
Turkey. After seeing the harvest, about one hundred farmers from the Çukurova
region pooled their savings. With government support, they purchased 60 tons
of *Sonora 64* seed from Mexico and planted it around Adana in the autumn of
1966.[^turkey]

`\newpage`{=latex}

## How Did Harvests Change in India?

During the 1960s, researchers in India and Pakistan adapted Mexican wheat
varieties to local conditions. As farmers planted these varieties, the
**Green Revolution** spread throughout South Asia.

![][harvest]{width=96%
alt="India’s annual wheat production was 12.26 million tons in 1964–65.
It fell to 10.40 million tons the following year and reached 20.09 million
tons in 1969–70."}

Within five years, India’s annual wheat production increased by **7.83 million
tons**. While the cultivated area expanded, yield per hectare also rose from
913 kilograms to 1,208 kilograms.[^india]

$$
\text{Rate of increase in production}
  = \frac{20.09 - 12.26}{12.26}
  \approx 0.639 = 63.9\%
$$

As grain became cheaper, poor families could afford more food. In areas with
limited irrigation, farmers benefited less from the yield increases. In some
regions, excessive irrigation and fertilizer use damaged water resources, and
the area planted with local wheat varieties declined.[^environment]

## With Whom Did He Want to Share the Nobel Prize?

Known as the “Father of the Green Revolution,” Borlaug received the **1970
Nobel Peace Prize** for helping to reduce hunger and thereby contributing to
peace. In Oslo, he described himself as a member of the team working against
hunger. He said that he regarded the responsibility that came with the award
as greater than the honor and wished to share both with his colleagues.[^nobel]

In a letter to the Food and Agriculture Organization of the United Nations,
he acknowledged the efforts of researchers, educators, public officials, and
**millions of farmers**.

&gt; “When the Nobel Committee awarded me the Nobel Peace Prize in 1970, it was
&gt; in reality awarding the prize to agriculture.”
&gt;
&gt; — [Norman Borlaug, November 3, 1970][letter]

[^phillips]: Ronald L. Phillips, US National Academy of Sciences,
    [_Norman E. Borlaug_][phillips] (2013, p. 8).

[^life]: American Phytopathological Society, [_Norman Borlaug_][life].

[^wheat]:
    US Department of Agriculture, [_High-Yielding Varieties of Wheat in
    Developing Countries_][wheat] (1971).

[^two-regions]:
    International Maize and Wheat Improvement Center (CIMMYT),
    [breeding work at Toluca][toluca].

[^india]:
    Ministry of Agriculture, India, [_Agricultural Statistics at a
    Glance 2023_, Table 2.5(a)][india].

[^turkey]:
    US Department of Agriculture, [record of the first plantings in Turkey][turkey]
    (1971, p. 20).

[^environment]:
    Prabhu Pingali, [the impacts and limits of the Green Revolution][environment]
    (_PNAS_, 2012). For local varieties, see [wheat farming in Punjab][punjab].

[^nobel]:
    [The Norwegian Nobel Committee’s reason for the award][nobel] and Borlaug’s
    [acceptance speech of December 10, 1970][speech].

[foundation]: <https://www.worldfoodprize.org/about/norman-borlaug/>
[phillips]: <https://www.nasonline.org/wp-content/uploads/2024/06/borlaug-norman.pdf#page=8>
[life]: <https://www.apsnet.org/edcenter/apsnetfeatures/Pages/NormanBorlaug.aspx>
[wheat]: <https://esmis.nal.usda.gov/sites/default/release-files/jq085j963/pr76f651q/3197xq56x/ERSF-09-11-1971_High_Yield_Varieties_of_Wheat_in_Developing_Countries.pdf>
[toluca]: <https://www.cimmyt.org/news/historic-wheat-research-station-poised-to-host-cutting-edge-research/>
[india]: <https://nccd.gov.in/uploads/Agricultural_Statistics_at_a_Glance_2023_64c3ac54bf.pdf#page=83>
[harvest]: borlaug-wheat-production.svg
[turkey]: <https://esmis.nal.usda.gov/sites/default/release-files/jq085j963/pr76f651q/3197xq56x/ERSF-09-11-1971_High_Yield_Varieties_of_Wheat_in_Developing_Countries.pdf#page=26>
[environment]: <https://doi.org/10.1073/pnas.0912953109>
[punjab]: <https://doi.org/10.1111/j.1467-8489.2008.00435.x>
[nobel]: <https://www.nobelpeaceprize.org/laureates/1970>
[speech]: <https://www.nobelprize.org/prizes/peace/1970/borlaug/acceptance-speech/>
[letter]: <https://www.fao.org/4/x5591E/x5591e0b.htm>

&lt;!-- To create a PDF, keep the Markdown and SVG files in the same directory.
Run the following command in that directory:
pandoc 'Norman Borlaug English.md' --pdf-engine=xelatex -o borlaug.pdf
--&gt;
