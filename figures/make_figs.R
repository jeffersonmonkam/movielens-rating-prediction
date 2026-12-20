# Rebuilds the README figures from the results saved by movielens.R.
# Run from the project folder, after movielens.R: source("figures/make_figs.R")
suppressPackageStartupMessages({library(tidyverse); library(scales)})
res <- readRDS("results/report_results.rds"); eda <- res$eda; ov <- eda$overview
dir.create("figures", showWarnings = FALSE)
th <- theme_minimal(base_size = 12) + theme(plot.title = element_text(face = "bold"), panel.grid.minor = element_blank(), plot.title.position = "plot")
save <- function(p, f, h = 4.2) ggsave(file.path("figures", f), p, width = 8, height = h, dpi = 150, bg = "white")

p1 <- eda$rating_dist %>% ggplot(aes(factor(rating), n, fill = rating %% 1 == 0)) + geom_col(show.legend = FALSE) +
  scale_fill_manual(values = c("TRUE" = "#2c7fb8", "FALSE" = "#a6bddb")) + scale_y_continuous(labels = comma) +
  labs(title = "Distribution of ratings in edx", subtitle = "Whole stars (dark) are far more common than half stars (light)",
       x = "Rating (stars)", y = "Number of ratings") + th
save(p1, "fig1_rating_distribution.png")

p2 <- eda$popularity %>% ggplot(aes(n, avg)) + geom_point(alpha = 0.15, size = 0.6, colour = "#2c7fb8") +
  geom_smooth(method = "loess", se = FALSE, colour = "#d95f0e") + scale_x_log10(labels = comma) +
  labs(title = "Movie popularity vs. average rating", subtitle = "Rarely rated movies have noisy, extreme averages",
       x = "Number of ratings of the movie (log scale)", y = "Average rating") + th
save(p2, "fig2_popularity.png")

p3 <- eda$genres %>% ggplot(aes(reorder(genre, avg), avg)) + geom_point(colour = "#2c7fb8") +
  geom_errorbar(aes(ymin = avg - 2 * se, ymax = avg + 2 * se), width = 0.3, colour = "#2c7fb8") +
  geom_hline(yintercept = ov$mean, linetype = "dashed", colour = "grey50") + coord_flip() +
  labs(title = "Average rating by genre", subtitle = "Dashed line: overall mean; bars: two standard errors",
       x = NULL, y = "Average rating") + th
save(p3, "fig3_genres.png", 5)

p4 <- eda$weekly %>% filter(n >= 100) %>% ggplot(aes(date, avg)) + geom_point(alpha = 0.4, size = 0.8, colour = "#2c7fb8") +
  geom_smooth(method = "loess", span = 0.3, se = FALSE, colour = "#d95f0e") +
  labs(title = "Average rating by week of rating", subtitle = "Smoothed trend used as the time effect",
       x = "Week of rating", y = "Average rating") + th
save(p4, "fig4_time_effect.png")

p5 <- res$results %>% mutate(Model = factor(Model, levels = rev(Model)), best = row_number() == n()) %>%
  ggplot(aes(RMSE, Model, fill = best)) + geom_col(show.legend = FALSE, width = 0.7) +
  geom_text(aes(label = sprintf("%.5f", RMSE)), hjust = -0.1, size = 3.5) +
  geom_vline(xintercept = 0.86490, linetype = "dashed", colour = "firebrick") +
  scale_fill_manual(values = c("TRUE" = "#d95f0e", "FALSE" = "#2c7fb8")) +
  coord_cartesian(xlim = c(0.75, 1.12)) +
  labs(title = "Validation RMSE of the six models", subtitle = "Dashed line: course target of 0.86490 (x-axis starts at 0.75)",
       x = "RMSE on the validation set", y = NULL) + th
save(p5, "fig5_model_comparison.png", 4)

