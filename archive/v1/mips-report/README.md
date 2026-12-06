# mips-report

Another group's report, kept as a reference. It is **not** a deliverable of this project and its
authors are not the authors of this repository.

| File | Contents |
|---|---|
| `report.tex` | Source, as received |
| `report.pdf` | Built output, as received |
| `refs.bib` | Its bibliography |

The report is *Thiết kế CPU pipeline 5 tầng kiến trúc MIPS và mô phỏng bộ điều khiển cache*, by Nhóm
03: Chu Nguyễn Thái Sơn, Đinh Công Khang, Nguyễn Văn Thành Huy, Phan Văn Huy and Hà Minh Dũng. Same
instructor, different group.

To rebuild it, which you only need if you edit the source:

```powershell
cd mips-report
latexmk -xelatex report.tex
```

## Why it is here

This project's demo geometry and its cache-controller brief grew out of that assignment, and the
group's treatment of a five-stage MIPS pipeline is the cleanest account available to us of the core
side. Their design is the subject of the MIPS frame in the class deck, and the deck attributes that
material to them.

Do not cite this folder for our numbers. The cache model, the RTL, the sweeps and every measured
value in [REPORT-VI.md](../REPORT-VI.md) are ours. Numbers measured on their core are not numbers
measured on our controller, and their cache controller is not ours.
