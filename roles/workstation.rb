name 'workstation'
description 'Wraps all required recipes for my typical workstation setup.'

run_list(
  'role[barebones]',
  'recipe[woodenbits::catnap]',
  'recipe[woodenbits::tlp]',
  'recipe[woodenbits::printers]',
  'recipe[woodenbits::user-packages]',
  'recipe[woodenbits::webcam]',
  'recipe[woodenbits::dev]',
  'recipe[woodenbits::dev-salesforce]'
)
