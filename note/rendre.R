# Rend la note en HTML puis en PDF (Chrome headless, sans LaTeX). Lancer depuis la racine : Rscript note/rendre.R
if (!nzchar(Sys.which("pandoc")) && !nzchar(Sys.getenv("RSTUDIO_PANDOC"))) {
  Sys.setenv(RSTUDIO_PANDOC = "C:/Program Files/RStudio/resources/app/bin/quarto/bin/tools")
}
racine <- normalizePath(".")
rmarkdown::render("note/note.Rmd", output_dir = file.path(racine, "note"), knit_root_dir = racine,
                  intermediates_dir = tempdir(), quiet = TRUE)
chrome <- Filter(nzchar, c(Sys.which(c("google-chrome", "chromium", "chrome")),
                           "C:/Program Files/Google/Chrome/Application/chrome.exe"))
chrome <- chrome[file.exists(chrome)][1]
if (is.na(chrome)) stop("Chrome introuvable : impossible de produire note/note.pdf")
system2(chrome, c("--headless", "--disable-gpu", "--no-sandbox", "--no-pdf-header-footer",
                  paste0("--print-to-pdf=", file.path(racine, "note", "note.pdf")),
                  paste0("file:///", file.path(racine, "note", "note.html"))), stdout = FALSE, stderr = FALSE)
message("note/note.html et note/note.pdf")
