# Run from the project folder. R packages come from renv.lock.
RUN = jupyter nbconvert --to html --execute --ExecutePreprocessor.timeout=600 --output-dir dashboard/qa

.PHONY: setup data forecast test dic vo all

setup:
	Rscript -e 'renv::restore(prompt = FALSE)' -e 'IRkernel::installspec()'

data:
	$(RUN) notebook.ipynb

forecast:
	$(RUN) forecast.ipynb

test:
	Rscript -e 'testthat::test_dir("scripts", stop_on_failure = TRUE)' \
	        -e 'testthat::test_dir("dashboard/deaths-in-custody/tests", stop_on_failure = TRUE)' \
	        -e 'testthat::test_dir("dashboard/violent-offenses/tests", stop_on_failure = TRUE)'

dic:
	Rscript -e 'shiny::runApp("dashboard/deaths-in-custody", launch.browser = TRUE)'

vo:
	Rscript -e 'shiny::runApp("dashboard/violent-offenses", launch.browser = TRUE)'

all: data forecast test
