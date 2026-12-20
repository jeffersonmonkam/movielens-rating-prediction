################################################################################
# HarvardX PH125.9x Data Science: Capstone - MovieLens Project
# Movie rating prediction: regularized biases + time effect + hybrid
# matrix factorization on residuals
# Author: Jefferson Monkam Tchayo
#
# Run time: about 20-40 minutes on a laptop with 16 GB of RAM.
# Output: results/report_results.rds (read by movielens_report.Rmd)
################################################################################

##########################################################
# Phase 1: Create edx and final_holdout_test sets
# (code provided by the course, unchanged)
##########################################################

# Note: this process could take a couple of minutes

if(!require(tidyverse)) install.packages("tidyverse", repos = "http://cran.us.r-project.org")
if(!require(caret)) install.packages("caret", repos = "http://cran.us.r-project.org")

library(tidyverse)
library(caret)

# MovieLens 10M dataset:
# https://grouplens.org/datasets/movielens/10m/
# http://files.grouplens.org/datasets/movielens/ml-10m.zip

options(timeout = 120)

dl <- "ml-10M100K.zip"
if(!file.exists(dl))
  download.file("https://files.grouplens.org/datasets/movielens/ml-10m.zip", dl)

ratings_file <- "ml-10M100K/ratings.dat"
if(!file.exists(ratings_file))
  unzip(dl, ratings_file)

movies_file <- "ml-10M100K/movies.dat"
if(!file.exists(movies_file))
  unzip(dl, movies_file)

ratings <- as.data.frame(str_split(read_lines(ratings_file), fixed("::"), simplify = TRUE),
                         stringsAsFactors = FALSE)
colnames(ratings) <- c("userId", "movieId", "rating", "timestamp")
ratings <- ratings %>%
  mutate(userId = as.integer(userId),
         movieId = as.integer(movieId),
         rating = as.numeric(rating),
         timestamp = as.integer(timestamp))

movies <- as.data.frame(str_split(read_lines(movies_file), fixed("::"), simplify = TRUE),
                        stringsAsFactors = FALSE)
colnames(movies) <- c("movieId", "title", "genres")
movies <- movies %>%
  mutate(movieId = as.integer(movieId))

movielens <- left_join(ratings, movies, by = "movieId")

# Final hold-out test set will be 10% of MovieLens data
set.seed(1, sample.kind="Rounding") # if using R 3.6 or later
# set.seed(1) # if using R 3.5 or earlier
test_index <- createDataPartition(y = movielens$rating, times = 1, p = 0.1, list = FALSE)
edx <- movielens[-test_index,]
temp <- movielens[test_index,]

# Make sure userId and movieId in final hold-out test set are also in edx set
final_holdout_test <- temp %>%
  semi_join(edx, by = "movieId") %>%
  semi_join(edx, by = "userId")

# Add rows removed from final hold-out test set back into edx set
removed <- anti_join(temp, final_holdout_test)
edx <- rbind(edx, removed)

rm(dl, ratings, movies, test_index, temp, movielens, removed)

##########################################################
# Phase 2: Packages, helpers and internal split of edx
##########################################################

for (pkg in c("lubridate", "scales", "recosystem")) {
  if (!require(pkg, character.only = TRUE))
    install.packages(pkg, repos = "http://cran.us.r-project.org")
}
library(lubridate)
library(scales)
library(recosystem)

dir.create("results", showWarnings = FALSE)

# Loss function used throughout the project
RMSE <- function(true_ratings, predicted_ratings) {
  sqrt(mean((true_ratings - predicted_ratings)^2))
}

# Keep predictions inside the valid rating scale
clamp <- function(x) pmin(pmax(x, 0.5), 5)

# Threads for recosystem (leave one core free)
n_threads <- max(1, parallel::detectCores() - 1)

# Add the week of the rating, used for the time effect
add_week <- function(df) {
  df %>% mutate(week = timestamp %/% (7 * 24 * 3600))   # weeks since 1970-01-01
}

edx <- add_week(edx)
final_holdout_test <- add_week(final_holdout_test)

# final_holdout_test is NOT used again until the very last step.
# Model choice and tuning use a 90/10 split of edx only.
set.seed(2024, sample.kind = "Rounding")
val_index <- createDataPartition(y = edx$rating, times = 1, p = 0.1, list = FALSE)
train_set <- edx[-val_index, ]
temp      <- edx[val_index, ]

# Users and movies in the validation set must also be in the training set
val_set <- temp %>%
  semi_join(train_set, by = "movieId") %>%
  semi_join(train_set, by = "userId")
train_set <- rbind(train_set, anti_join(temp, val_set, by = names(temp)))

rm(val_index, temp)

##########################################################
# Phase 3: Exploratory data analysis (edx only)
##########################################################

eda <- list()

eda$overview <- edx %>%
  summarize(ratings = n(),
            users   = n_distinct(userId),
            movies  = n_distinct(movieId),
            mean    = mean(rating),
            sd      = sd(rating),
            first   = as_date(as_datetime(min(timestamp))),
            last    = as_date(as_datetime(max(timestamp))))
eda$overview$sparsity <- 1 - eda$overview$ratings / (eda$overview$users * eda$overview$movies)
eda$missing <- sum(is.na(edx))

# Rating values, and the date the first half-star rating appears
eda$rating_dist <- edx %>% count(rating) %>% mutate(share = n / sum(n))
eda$first_half_star <- edx %>%
  filter(rating %% 1 != 0) %>%
  summarize(first = as_date(as_datetime(min(timestamp)))) %>%
  pull(first)

# Activity of movies and users
eda$movie_counts <- edx %>% count(movieId, name = "n")
eda$user_counts  <- edx %>% count(userId, name = "n")

# Do popular movies get better ratings?
eda$popularity <- edx %>%
  group_by(movieId) %>%
  summarize(n = n(), avg = mean(rating), .groups = "drop")

# Single genres (a movie can have several), computed without expanding edx
genre_list <- c("Action", "Adventure", "Animation", "Children", "Comedy", "Crime",
                "Documentary", "Drama", "Fantasy", "Film-Noir", "Horror", "IMAX",
                "Musical", "Mystery", "Romance", "Sci-Fi", "Thriller", "War", "Western")
eda$genres <- map_dfr(genre_list, function(g) {
  r <- edx$rating[str_detect(edx$genres, fixed(g))]
  tibble(genre = g, n = length(r), avg = mean(r), se = sd(r) / sqrt(length(r)))
}) %>% filter(n > 0) %>% arrange(desc(avg))
eda$n_genre_combos <- n_distinct(edx$genres)

# Average rating by week of rating (time effect)
eda$weekly <- edx %>%
  group_by(week) %>%
  summarize(avg = mean(rating), n = n(), .groups = "drop") %>%
  mutate(date = as_date(week * 7))

print(eda$overview)
print(eda$genres)

##########################################################
# Phase 4: Models trained on train_set, scored on val_set
##########################################################

mu <- mean(train_set$rating)
results <- tibble(Model = character(), RMSE = numeric())

# Model 1: same rating (the mean) for everyone
results <- add_row(results, Model = "1. Global mean", RMSE = RMSE(val_set$rating, mu))

# Model 2: movie effect
b_i <- train_set %>% group_by(movieId) %>% summarize(b_i = mean(rating - mu), .groups = "drop")
pred <- val_set %>% left_join(b_i, by = "movieId") %>% mutate(p = mu + b_i) %>% pull(p)
results <- add_row(results, Model = "2. Movie effect", RMSE = RMSE(val_set$rating, pred))

# Model 3: movie + user effects
b_u <- train_set %>% left_join(b_i, by = "movieId") %>%
  group_by(userId) %>% summarize(b_u = mean(rating - mu - b_i), .groups = "drop")
pred <- val_set %>% left_join(b_i, by = "movieId") %>% left_join(b_u, by = "userId") %>%
  mutate(p = mu + b_i + b_u) %>% pull(p)
results <- add_row(results, Model = "3. Movie + user effects", RMSE = RMSE(val_set$rating, pred))

rm(b_i, b_u, pred)

# Fit regularized effects. Each effect is estimated on what the previous ones
# leave unexplained, and shrunk toward 0 by lambda.
fit_biases <- function(train, lambda, use_genre_time = TRUE) {
  mu <- mean(train$rating)
  b_i <- train %>% group_by(movieId) %>%
    summarize(b_i = sum(rating - mu) / (n() + lambda), .groups = "drop")
  train <- train %>% left_join(b_i, by = "movieId")
  b_u <- train %>% group_by(userId) %>%
    summarize(b_u = sum(rating - mu - b_i) / (n() + lambda), .groups = "drop")
  fit <- list(mu = mu, b_i = b_i, b_u = b_u, use_genre_time = use_genre_time)
  if (use_genre_time) {
    train <- train %>% left_join(b_u, by = "userId")
    fit$b_g <- train %>% group_by(genres) %>%
      summarize(b_g = sum(rating - mu - b_i - b_u) / (n() + lambda), .groups = "drop")
    train <- train %>% left_join(fit$b_g, by = "genres")
    # weekly residuals are smoothed with loess, because single weeks are noisy
    weekly <- train %>% group_by(week) %>%
      summarize(r = mean(rating - mu - b_i - b_u - b_g), n = n(), .groups = "drop")
    smooth <- loess(r ~ week, data = weekly, weights = n, span = 0.3, degree = 1)
    fit$b_t <- tibble(week = weekly$week, b_t = as.numeric(predict(smooth, weekly)))
  }
  fit
}

predict_biases <- function(fit, newdata) {
  out <- newdata %>%
    left_join(fit$b_i, by = "movieId") %>%
    left_join(fit$b_u, by = "userId") %>%
    mutate(b_i = coalesce(b_i, 0), b_u = coalesce(b_u, 0))
  p <- fit$mu + out$b_i + out$b_u
  if (fit$use_genre_time) {
    out <- out %>%
      left_join(fit$b_g, by = "genres") %>%
      left_join(fit$b_t, by = "week") %>%
      mutate(b_g = coalesce(b_g, 0), b_t = coalesce(b_t, 0))
    p <- p + out$b_g + out$b_t
  }
  p
}

# Model 4: regularized movie + user effects, lambda tuned on val_set
lambdas <- seq(3, 7, 0.5)
tune_m4 <- sapply(lambdas, function(l) {
  RMSE(val_set$rating, clamp(predict_biases(fit_biases(train_set, l, FALSE), val_set)))
})
lambda_m4 <- lambdas[which.min(tune_m4)]
results <- add_row(results, Model = "4. Regularized movie + user", RMSE = min(tune_m4))

# Model 5: adds genre-combination and smoothed time effects
tune_m5 <- sapply(lambdas, function(l) {
  RMSE(val_set$rating, clamp(predict_biases(fit_biases(train_set, l, TRUE), val_set)))
})
lambda_m5 <- lambdas[which.min(tune_m5)]
results <- add_row(results, Model = "5. Regularized movie + user + genre + time", RMSE = min(tune_m5))

lambda_tuning <- tibble(lambda = lambdas, `Model 4` = tune_m4, `Model 5` = tune_m5)
print(results)

# Model 6 (hybrid): matrix factorization learns what the bias model misses.
# recosystem is trained on the residuals of Model 5.
bias_fit <- fit_biases(train_set, lambda_m5, TRUE)
train_resid <- train_set$rating - predict_biases(bias_fit, train_set)
val_bias    <- predict_biases(bias_fit, val_set)

train_reco <- data_memory(train_set$userId, train_set$movieId, rating = train_resid, index1 = TRUE)
val_reco   <- data_memory(val_set$userId, val_set$movieId, index1 = TRUE)

set.seed(2024, sample.kind = "Rounding")
reco <- Reco()
reco_tuning <- reco$tune(train_reco, opts = list(
  dim = c(30, 50), lrate = c(0.05, 0.1),
  costp_l2 = c(0.01, 0.1), costq_l2 = 0.1,
  costp_l1 = 0, costq_l1 = 0,
  nthread = n_threads, niter = 10, nfold = 3, verbose = FALSE
))
best_opts <- reco_tuning$min
print(best_opts)

set.seed(2024, sample.kind = "Rounding")
reco$train(train_reco, opts = c(best_opts, nthread = n_threads, niter = 30, verbose = FALSE))
val_pred <- clamp(val_bias + reco$predict(val_reco, out_memory()))
results <- add_row(results, Model = "6. Hybrid: Model 5 + matrix factorization on residuals",
                   RMSE = RMSE(val_set$rating, val_pred))
print(results)

rm(train_reco, val_reco, train_resid, val_bias, val_pred, reco, bias_fit)
gc()

##########################################################
# Phase 5: Final model on all of edx, scored ONCE on final_holdout_test
##########################################################

final_fit <- fit_biases(edx, lambda_m5, TRUE)
edx_resid <- edx$rating - predict_biases(final_fit, edx)
holdout_bias <- predict_biases(final_fit, final_holdout_test)

edx_reco     <- data_memory(edx$userId, edx$movieId, rating = edx_resid, index1 = TRUE)
holdout_reco <- data_memory(final_holdout_test$userId, final_holdout_test$movieId, index1 = TRUE)

set.seed(2024, sample.kind = "Rounding")
final_reco <- Reco()
final_reco$train(edx_reco, opts = c(best_opts, nthread = n_threads, niter = 30, verbose = FALSE))
final_pred <- clamp(holdout_bias + final_reco$predict(holdout_reco, out_memory()))

final_rmse <- RMSE(final_holdout_test$rating, final_pred)
errors <- final_holdout_test$rating - final_pred
final_diag <- tibble(
  Metric = c("RMSE", "MAE", "Share within 0.5 star", "Share within 1 star"),
  Value  = c(final_rmse, mean(abs(errors)), mean(abs(errors) <= 0.5), mean(abs(errors) <= 1))
)

cat(sprintf("\nFINAL HOLD-OUT RMSE: %.5f\n\n", final_rmse))
print(final_diag)

##########################################################
# Save small result objects for the report
##########################################################

saveRDS(list(
  eda = eda, results = results, lambda_tuning = lambda_tuning,
  lambda_m4 = lambda_m4, lambda_m5 = lambda_m5,
  best_opts = best_opts, final_rmse = final_rmse, final_diag = final_diag,
  n_train = nrow(train_set), n_val = nrow(val_set),
  n_edx = nrow(edx), n_holdout = nrow(final_holdout_test),
  run_date = Sys.Date(), r_version = R.version.string
), "results/report_results.rds")

rm(edx_reco, holdout_reco, edx_resid, holdout_bias, final_reco, final_pred, errors)
gc()
