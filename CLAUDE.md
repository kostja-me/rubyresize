Create a minimal web API that is meant for caching and resizing photos. It should be production-ready and ready to deploy.

The main endpoint should work like so:

```
/image?uri=REMOTE_IMAGE_URI
```

It should be able to accept optional arguments to resize:

```
/image?uri=REMOTE_IMAGE_URI&width=200
/image?uri=REMOTE_IMAGE_URI&height=200
```

If the image is square (ie. 600x600) it would resize the image to 200x200. If the image is NOT square, it would resize the image so that the given dimension is satisifed.

For example if the image is 600px wide and 1200px tall, and the parameter says `height=200`, then the image should be resized to 100px wide and 200px tall to retain the proper aspect ratio.

One additional parameter should be accepted, `force_refresh=true|false`, which - if `true` - needs to discard the cached image and carry out the request fresh.

Allow only the following formats: JPEG, PNG. Anything else should return a `415 Unsupported Media Type` response.

The format should be inferred from the MIME type in the headers returned from the original image's servers with the file extension (if any) as a strong hint as well.

Remember, not all URLs will have an extension, not all servers will serve with a `Content-Type` header, and some headers or extensions could be wrong or misleading (ie. a PNG file could have the wrong extension of TXT for example).

Make sure to test the file type requested to make sure it conforms to these requirements. If it doesn't, an error must be returned.

 * Use `ruby-vips` to resize photos (which uses `libvips` under the hood) if requested
 * Ruby is the application's language - version `3.4.4`
 * You may use any required Ruby gems, but stick to Ruby language built in methods whenever possible
 * Use Bundler to handle the gems and use a Gemfile
 * For the HTTP framework, use `roda`
 * Only allow GET type requests, which at minimum provide a `uri` query parameter, Everything else should return a `405 Method Not Allowed` response in case of a different method, or a `400 Bad Request` in case of a missing `uri`
 * Environment variables should be loaded and used - loadable from the `.env` file
 * Use the Puma gem for the HTTP server
 * Make sure to create a Rack `config.ru` file to start the application
 * Include a `Procfile` so it's possible to run with `foreman`
 * Make sure to serve the correct `Content-Type` headers in the response
 * Make sure to provide cache headers with an expiry of 1 year

Each unique image served should be saved to disk for caching purposes. Each image should be saved with its requested dimensions (if any). The local filename should be as follows:

```
[BASE64_HASH_OF_URI].[OPTIONAL_DIMENSIONS].[EXTENSION]
```

So for a hypothetical request to `/image?uri=https://example.com/image.jpg`, the filename should be:

```
aHR0cHM6Ly9leGFtcGxlLmNvbS9pbWFnZS5qcGc=.jpg
```

And, for the same request but with a dimension parameter of `height=200`, the filename should be:

```
aHR0cHM6Ly9leGFtcGxlLmNvbS9pbWFnZS5qcGc=.200x300.jpg
```

The "cached" copies should be saved in a folder - default `storage` - which needs to be overwritable via an environment variable.

There needs to be a configurable maximum file size allowed - default 5MB. Make this changeable via an environment variable as well. If an image goes over this size, a `413 Content Too Large` error needs to be returned. To determine if the image is too large, you will need to look for the `Content-Length` header. If the header shows a file size too large, you must return the error. But sometimes this header does not exist or is wrong - so you must also be able to terminate the request for the image itself before the whole thing is downloaded into memory to prevent attacks involving really large files.
