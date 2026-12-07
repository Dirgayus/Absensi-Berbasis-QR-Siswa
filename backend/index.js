
require('dotenv').config();

const express = require('express');

const { app, setPoolForTests } = require('./server');
const { createDatabasePool } = require('./database');

// Membuat koneksi ke Supabase
const pool = createDatabasePool();

// Memasukkan koneksi database ke aplikasi Express
setPoolForTests(pool);

// Mengekspor aplikasi Express untuk Vercel
module.exports = app;
