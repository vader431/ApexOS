import express from 'express';
import path from 'path';
import { fileURLToPath } from 'url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const app = express();
const PORT = 3000;
const HOST = '0.0.0.0';

// Serve the static website directory
const websiteDir = path.join(__dirname, 'website');
app.use(express.static(websiteDir));

// Serve root documentation files referenced from the website footer
app.get('/README.md', (req, res) => {
  res.sendFile(path.join(__dirname, 'README.md'));
});

app.get('/TODO.md', (req, res) => {
  res.sendFile(path.join(__dirname, 'TODO.md'));
});

app.get('/CHANGELOG.md', (req, res) => {
  res.sendFile(path.join(__dirname, 'CHANGELOG.md'));
});

// Fallback to website/index.html
app.get('*', (req, res) => {
  res.sendFile(path.join(websiteDir, 'index.html'));
});

app.listen(PORT, HOST, () => {
  console.log(`Apex OS Web Hub running at http://${HOST}:${PORT}`);
});
