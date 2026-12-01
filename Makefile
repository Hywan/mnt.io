install: install-css install-search

install-css: build-site
	cp public/giallo.css static/style/syntax-theme.css

install-search: build-site build-search
	cp public/search/pagefind-ui.js static/search/

build-site:
	export PATH=".:$$PATH"; zola build --drafts

build-css:
	lightningcss static/style/*.css --minify --output-dir static/style/min/

build-search:
	export PATH=".:$$PATH"; pagefind --site public/ --output-subdir search/ --glob '{articles/*/index.html,series/*/*/index.html}'

build: build-site build-css build-search

watch:
	zola serve --drafts && fg
