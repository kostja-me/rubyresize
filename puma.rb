port ENV.fetch('PORT', 3000)
environment ENV.fetch('RACK_ENV', 'development')

threads_count = ENV.fetch('THREADS', 5).to_i
threads threads_count, threads_count

preload_app!