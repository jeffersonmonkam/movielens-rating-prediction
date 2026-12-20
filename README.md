# 🎬 MovieLens 10M: Hybrid Movie Rating Prediction in R

[![HarvardX](https://img.shields.io/badge/HarvardX-PH125.9x%20Data%20Science%20Capstone-A51C30?style=flat&logo=edx&logoColor=white)](https://www.edx.org/certificates/professional-certificate/harvardx-data-science)
![R](https://img.shields.io/badge/R-4.3.3-276DC3?style=flat&logo=r&logoColor=white)
![Tidyverse](https://img.shields.io/badge/Tidyverse-2.0.0-1A162D?style=flat&logo=tidyverse&logoColor=white)
![caret](https://img.shields.io/badge/caret-6.0.94-013243?style=flat)
![recosystem](https://img.shields.io/badge/recosystem-0.5.1_(LIBMF)-0f62fe?style=flat)
![Model](https://img.shields.io/badge/Model-Biases_%2B_Matrix_Factorization_on_residuals-0466C8?style=flat)
![Dataset](https://img.shields.io/badge/Dataset-MovieLens_10M-ff69b4?style=flat)
![R Markdown](https://img.shields.io/badge/Report-R_Markdown_%2F_LaTeX-008080?style=flat&logo=latex&logoColor=white)
[![R code check](https://github.com/jeffersonmonkam/movielens-rating-prediction/actions/workflows/check.yml/badge.svg)](https://github.com/jeffersonmonkam/movielens-rating-prediction/actions/workflows/check.yml)
![Final RMSE](https://img.shields.io/badge/Final_RMSE-0.78405-brightgreen?style=flat)
![Target](https://img.shields.io/badge/Target-%3C_0.86490-success?style=flat)
![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)

## Overview

This project predicts the star rating a user gives a movie, using the
[MovieLens 10M](https://grouplens.org/datasets/movielens/10m/) dataset from GroupLens Research
(10,000,054 ratings). It was built for the **HarvardX PH125.9x Data Science Capstone**.

The models build on each other, from the overall mean to a **hybrid model**: regularized movie,
user, genre and time effects, followed by **matrix factorization trained on what those effects
leave unexplained** (`recosystem` / LIBMF). Every choice is made on a validation split of `edx`;
the course's `final_holdout_test` set (999,999 ratings) is used only once, at the very end.

**Final hold-out RMSE: `0.78405`**, which is `0.08085` below the `0.86490` target.

---

## 📸 Key Figures

All figures come from the `edx` set only. They are rebuilt by `figures/make_figs.R`.

### 1. Distribution of ratings
*Whole stars make up 79.5% of ratings. Half stars only appear from February 2003 onward.*

![Distribution of ratings](figures/fig1_rating_distribution.png)

### 2. Movie popularity vs. average rating
*Movies with at least 1,000 ratings average 3.46 stars, against 3.05 for movies with 10 or fewer,
whose averages are also much more spread out. This is why the effects are regularized.*

![Popularity vs average rating](figures/fig2_popularity.png)

### 3. Average rating by genre
*Film-Noir averages 4.01 stars and Horror 3.27. The 797 genre combinations are used as a group effect.*

![Average rating by genre](figures/fig3_genres.png)

### 4. Change in ratings over time
*Yearly averages range from 3.43 (2004) to 3.62 (1999). A smoothed weekly trend is used as the time effect.*

![Time effect](figures/fig4_time_effect.png)

### 5. Model comparison
*Matrix factorization on the residuals brings the largest gain after the movie and user effects.*

![Model comparison](figures/fig5_model_comparison.png)

---

## 📊 Results

All six models were trained on 90% of `edx` and scored on the remaining 10%. Only the best model
was retrained on all of `edx` and scored once on `final_holdout_test`.

| Model | Evaluation set | RMSE | Change |
| :--- | :--- | :---: | :---: |
| **1. Global mean** ($\mu$) | Validation | `1.05968` | — |
| **2. Movie effect** ($\mu + b_i$) | Validation | `0.94235` | `-0.11733` |
| **3. Movie + user effects** ($\mu + b_i + b_u$) | Validation | `0.86383` | `-0.07853` |
| **4. Regularized movie + user** ($\lambda = 4.5$) | Validation | `0.86319` | `-0.00063` |
| **5. + genre and smoothed weekly time effects** ($\lambda = 4.5$) | Validation | `0.86280` | `-0.00040` |
| **6. Hybrid: Model 5 + matrix factorization on residuals** | Validation | `0.78698` | `-0.07582` |
| **Final model** (Model 6 retrained on all of `edx`) | `final_holdout_test` | **`0.78405`** | Beats the 0.86490 target |

### Final hold-out diagnostics

| Metric | Value |
| :--- | :---: |
| RMSE | `0.78405` |
| MAE | `0.59849` |
| Predictions within ±0.5 star | 52.2% |
| Predictions within ±1 star | 82.2% |

---

## 🏗️ Pipeline

```mermaid
flowchart LR
    A[MovieLens 10M] --> B[Course split]
    B --> C[edx<br/>9,000,055 ratings]
    B --> D[final_holdout_test<br/>999,999 ratings]
    C --> E[train_set 90%]
    C --> F[val_set 10%]
    E --> G[Models 1-5<br/>bias effects, lambda tuned on val_set]
    G --> H[Residuals of Model 5]
    H --> I[Matrix factorization<br/>3-fold CV on train_set]
    I --> J[Best model]
    J --> K[Retrain on all of edx]
    K --> L[Score once on final_holdout_test]
    D --> L
```

## ✨ Key Features

* **No data leakage.** `final_holdout_test` is never used for exploration, tuning or model choice.
* **Hybrid model.** The bias model explains general tendencies (popular movies, harsh users);
  matrix factorization then learns individual tastes from the leftover errors.
* **Time effect.** Weekly average errors are smoothed with a weighted LOESS curve.
* **Tuned with care.** The penalty $\lambda$ is chosen on the validation set; matrix factorization
  settings (factors, learning rate, penalties) are chosen by 3-fold cross-validation.
  Selected: 50 factors, learning rate 0.05, penalties 0.01 (users) and 0.1 (movies).
* **Report always matches the code.** Every number in the PDF is computed from the saved results.
* **Automatic check.** A GitHub Actions workflow checks on every push that the required files exist
  and that the R script and the report code are valid R.

## 🧰 Tech Stack

| Category | Tool | Version used |
| :--- | :--- | :---: |
| Language | R | 4.3.3 |
| Data handling | tidyverse (dplyr, stringr, lubridate, readr) | 2.0.0 |
| Plots | ggplot2, scales | 3.4.4 |
| Data splitting | caret | 6.0.94 |
| Matrix factorization | recosystem (LIBMF, parallel SGD) | 0.5.1 |
| Report | rmarkdown, knitr, kableExtra, LaTeX | kableExtra 1.4.0 |
| Automation | GitHub Actions | — |

## 📂 Repository Structure

```
.
├── .github/
│   └── workflows/
│       └── check.yml                    # Checks files and R code on every push
├── figures/
│   ├── make_figs.R                      # Rebuilds the figures below from the saved results
│   ├── fig1_rating_distribution.png
│   ├── fig2_popularity.png
│   ├── fig3_genres.png
│   ├── fig4_time_effect.png
│   └── fig5_model_comparison.png
├── .gitignore                           # Excludes the MovieLens data and result caches
├── LICENSE                              # MIT License
├── README.md
├── movielens-rating-prediction.Rproj    # RStudio project
├── movielens.R                          # Full pipeline: data, exploration, 6 models, final RMSE
├── movielens_report.Rmd                 # Report source
└── movielens_report.pdf                 # Report (PDF)
```

The MovieLens data are not included: GroupLens does not allow redistribution, and `movielens.R`
downloads them automatically.

## 💻 Run It Yourself

1. **Clone the repository**
   ```bash
   git clone https://github.com/jeffersonmonkam/movielens-rating-prediction.git
   cd movielens-rating-prediction
   ```
2. **Open the project** by double-clicking `movielens-rating-prediction.Rproj` in RStudio.
3. **Run the pipeline.** Packages and data are installed and downloaded automatically.
   ```r
   source("movielens.R")
   ```
   The run took about 11 minutes on a 2-core machine with 8 GB of RAM; at least 8 GB is needed.
4. **Build the report** (needs LaTeX, for example `tinytex::install_tinytex()`):
   ```r
   rmarkdown::render("movielens_report.Rmd")
   ```
5. **Rebuild the figures** (optional): `source("figures/make_figs.R")`

Results can vary slightly between runs, because `recosystem` trains on several threads.

## 📄 License

MIT, see [LICENSE](LICENSE). The MovieLens data belong to GroupLens Research (Harper & Konstan, 2015).

## 👤 Author

**Jefferson Monkam Tchayo**

GitHub: [@jeffersonmonkam](https://github.com/jeffersonmonkam)

Completed as the MovieLens project of the HarvardX Professional Certificate in Data Science (PH125.9x).
