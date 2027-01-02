if nixCats("navigation-startup") then
  require("oil").setup({
    view_options = {
      show_hidden = true,
    },
  })

  vim.keymap.set("n", "-", function()
    require("oil").open()
  end, { desc = "Open oil buffer" })
end
