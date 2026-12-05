/** @type {import('tailwindcss').Config} */
export default {
  content: ['./index.html', './src/**/*.{js,jsx}'],
  darkMode: 'class',
  theme: {
    extend: {
      colors: {
        brand: {
          50: '#eef6f3',
          100: '#d4eae1',
          200: '#abd5c6',
          300: '#7ab9a5',
          400: '#4e9b84',
          500: '#357e69',
          600: '#276454',
          700: '#205145',
          800: '#1b4138',
          900: '#17362f',
        },
      },
    },
  },
  plugins: [],
};
